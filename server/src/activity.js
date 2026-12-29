// Daily steps, and an estimate of night rest. The watch has no sleep message,
// so rest is the longest stretch of a night in which it counted no steps.
const MIN = 60_000;
const HOUR = 60 * MIN;
const DAY = 24 * HOUR;

const MOVING = 10; // steps between two reports; fewer is a turn in bed
const MAX_GAP = 40 * MIN; // without a report for longer than this, we do not know
const SHORT_BREAK = 25 * MIN; // getting up for the bathroom does not end the night
const MIN_REST = 3 * HOUR;
const CHARGED = 3; // battery percent gained: the watch was on its charger, not worn

export const localDay = (at, timezone) => new Date(at + timezone * HOUR).toISOString().slice(0, 10);
export const localHour = (at, timezone) => new Date(at + timezone * HOUR).getUTCHours();

/** Rest in one night. `reports` are {at, steps, battery}, oldest first. */
export function estimateRest(reports) {
  const blocks = [];
  let block = null;
  let brokenAt = null; // when the wearer started moving after the current block
  const close = () => {
    if (block) blocks.push(block);
    block = null;
    brokenAt = null;
  };
  for (let i = 1; i < reports.length; i++) {
    const [a, b] = [reports[i - 1], reports[i]];
    if (b.at - a.at > MAX_GAP) {
      close();
      continue;
    }
    const steps = b.steps >= a.steps ? b.steps - a.steps : b.steps; // the counter restarts at midnight
    if (steps > MOVING) {
      brokenAt ??= a.at;
      continue;
    }
    if (block && brokenAt !== null && a.at - brokenAt > SHORT_BREAK) close();
    if (block && brokenAt !== null) block.breaks++;
    brokenAt = null;
    block ??= { from: a.at, minutes: 0, breaks: 0, low: a.battery, charged: false };
    block.to = b.at;
    block.minutes += (b.at - a.at) / MIN;
    if (b.battery !== null) {
      block.low = Math.min(block.low ?? b.battery, b.battery);
      if (b.battery - block.low >= CHARGED) block.charged = true;
    }
  }
  close();
  const best = blocks.sort((a, b) => b.minutes - a.minutes)[0];
  if (!best || best.charged || best.minutes * MIN < MIN_REST) return null;
  return { from: best.from, to: best.to, minutes: Math.round(best.minutes), breaks: best.breaks };
}

/** The last seven days of steps, nights and readings, newest first. A night is named after its morning. */
export function activity(db, imei, now, timezone) {
  const midnight = Math.floor((now + timezone * HOUR) / DAY) * DAY - timezone * HOUR;
  const steps = new Map(db.all('SELECT day, steps FROM steps WHERE imei = ?', imei).map((r) => [r.day, r.steps]));
  return Array.from({ length: 7 }, (_, i) => {
    const start = midnight - i * DAY;
    const day = localDay(start, timezone);
    const night = db.all('SELECT at, steps, battery FROM reports WHERE imei = ? AND at BETWEEN ? AND ? ORDER BY at',
      imei, start - 4 * HOUR, start + 12 * HOUR);
    const range = (kind) => {
      const r = db.get('SELECT MIN(value) AS min, MAX(value) AS max FROM health WHERE imei = ? AND kind = ? AND at >= ? AND at < ?',
        imei, kind, start, start + DAY);
      return r.min === null ? null : { ...r };
    };
    return { day, steps: steps.get(day) ?? null, rest: estimateRest(night), heartRate: range('heart_rate'), spo2: range('spo2') };
  });
}
