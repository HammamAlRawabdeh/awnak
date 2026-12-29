// Everything that happens between a watch message and what the app shows.
import { toAmrFile } from './amr.js';
import { localDay, localHour } from './activity.js';
import { rate } from './health.js';
import { encodeAudio, encodeCommand } from './protocol.js';
import { speech } from './speech.js';
import { isInside } from './zones.js';

const MIN = 60_000;
const DAY = 24 * 60 * MIN;
const LOW_BATTERY = 20;
const BATTERY_RECOVERED = 30;
const REPEAT_WINDOW = MIN; // the watch resends an alarm until it is acknowledged
const REMIND_AFTER = [2 * MIN, 5 * MIN]; // push an SOS or fall again while nobody has seen it
const URGENT = ['sos', 'fall', 'health'];
const RECHECK_AFTER = MIN; // a second reading sooner than this is the same measurement
const RECHECK_LIMIT = 6 * MIN; // alert anyway if the watch gives no second reading
const HEALTH_REPEAT = 30 * MIN;
const RESEND_AFTER = 30_000;
const MAX_SENDS = 5;
const GPS_BOOST = 6 * MIN; // a cold GPS start outdoors can take a few minutes

// "Locate now" is pointless an hour later; settings must arrive whenever the
// watch comes back.
const EXPIRES = { locate: 10 * MIN, heart_rate: 10 * MIN, blood_pressure: 10 * MIN, spo2: 10 * MIN, gps_boost: 5 * MIN };

export const watchName = (w) => w.name || `Watch ${w.imei.slice(-4)}`;

export function createHub({ db, push, geolocate, retentionDays = 30, timezone = 3, log = () => {}, now = Date.now }) {
  const online = new Map(); // imei -> function that writes to the watch's socket
  const speaking = new Map(); // imei -> voice message being sent to the watch
  let lastMinute = null;

  const watch = (imei) => db.get('SELECT * FROM watches WHERE imei = ?', imei);
  const lastLocation = (imei) =>
    db.get('SELECT lat, lon, accuracy, source, at FROM locations WHERE imei = ? ORDER BY at DESC, id DESC LIMIT 1', imei);

  /** The watch clock can be wrong before its first sync, so it is only believed when plausible. */
  const trustedTime = (t) => (t && t < now() + 10 * MIN && t > now() - 7 * DAY ? Math.min(t, now()) : now());

  function raise(imei, kind, { detail = null, location = null, at = now() } = {}) {
    const { lastInsertRowid } = db.run(
      'INSERT INTO alerts (imei, kind, detail, lat, lon, location_at, at) VALUES (?,?,?,?,?,?,?)',
      imei, kind, detail, location?.lat ?? null, location?.lon ?? null, location?.at ?? null, at);
    log(`ALERT ${imei} ${kind}`);
    notify(imei, Number(lastInsertRowid), kind, detail);
  }

  function notify(imei, id, kind, detail = null) {
    const w = watch(imei);
    if (!w.owner_id) return;
    const people = [w.owner_id, ...db.all('SELECT user_id FROM caregivers WHERE imei = ?', imei).map((c) => c.user_id)];
    for (const user of people) {
      // Not awaited: retries must not hold up the messages behind this one.
      push.alert(user, { id, imei, kind, detail, name: watchName(w) })
        .catch((e) => log(`ERROR push ${e.message}`));
    }
  }

  function updateStatus(imei, status) {
    if (!status) return;
    const w = watch(imei);
    db.run('UPDATE watches SET battery = ?, signal = ? WHERE imei = ?', status.battery, status.signal, imei);
    if (status.battery <= LOW_BATTERY && !w.low_battery_sent) {
      db.run('UPDATE watches SET low_battery_sent = 1 WHERE imei = ?', imei);
      raise(imei, 'low_battery', { detail: String(status.battery) });
    } else if (status.battery >= BATTERY_RECOVERED && w.low_battery_sent) {
      db.run('UPDATE watches SET low_battery_sent = 0 WHERE imei = ?', imei);
    }
  }

  function saveSteps(imei, steps, battery) {
    const at = now();
    db.run('UPDATE watches SET steps = ?, steps_at = ? WHERE imei = ?', steps, at, imei);
    db.run('INSERT INTO reports (imei, steps, battery, at) VALUES (?,?,?,?)', imei, steps, battery, at);
    // Soon after midnight the watch may still show yesterday's count, so a lower
    // number wins. Later a lower number means the watch was restarted.
    const larger = localHour(at, timezone) === 0 ? 'excluded.steps' : 'MAX(steps, excluded.steps)';
    db.run(`INSERT INTO steps (imei, day, steps) VALUES (?,?,?) ON CONFLICT(imei, day) DO UPDATE SET steps = ${larger}`,
      imei, localDay(at, timezone), steps);
  }

  /** Alerts once when the wearer crosses the edge of a safe zone. */
  function checkZones(imei, place) {
    for (const zone of db.all('SELECT * FROM zones WHERE imei = ?', imei)) {
      const inside = isInside(zone, place);
      if (inside === null || inside === (zone.inside === 1)) {
        if (inside === false && zone.inside === null) db.run('UPDATE zones SET inside = 0 WHERE id = ?', zone.id);
        continue;
      }
      db.run('UPDATE zones SET inside = ? WHERE id = ?', inside ? 1 : 0, zone.id);
      if (zone.inside !== null) raise(imei, inside ? 'zone_enter' : 'zone_exit', { detail: zone.name, location: place });
    }
  }

  function saveLocation(imei, { lat, lon, accuracy = null, source, at }) {
    const last = lastLocation(imei);
    db.run('INSERT INTO locations (imei, lat, lon, accuracy, source, at) VALUES (?,?,?,?,?,?)',
      imei, lat, lon, accuracy, source, at);
    const place = { lat, lon, accuracy, source, at };
    if (!last || at >= last.at) checkZones(imei, place);
    return place;
  }

  /** GPS when there is a fix, otherwise a Wi-Fi and cell lookup if one is configured. */
  async function resolveLocation(imei, m, urgent = false) {
    const at = trustedTime(m.time);
    db.run('UPDATE watches SET report_at = ?, report_gps = ? WHERE imei = ?', now(), m.gps ? 1 : 0, imei);
    if (m.gps) return saveLocation(imei, { ...m.gps, source: 'gps', at });
    const found = await geolocate(m, { urgent });
    return found && watch(imei) ? saveLocation(imei, { ...found, source: 'network', at }) : null;
  }

  function saveHealth(imei, m) {
    const add = (kind, value, value2 = null) =>
      value && db.run('INSERT INTO health (imei, kind, value, value2, at) VALUES (?,?,?,?,?)', imei, kind, value, value2, now());
    add('heart_rate', m.heartRate);
    if (m.systolic && m.diastolic) add('blood_pressure', m.systolic, m.diastolic);
    add('spo2', m.spo2);
    if (m.heartRate) checkReading(imei, 'heart_rate', m.heartRate);
    if (m.systolic && m.diastolic) checkReading(imei, 'blood_pressure', m.systolic, m.diastolic);
    if (m.spo2) checkReading(imei, 'spo2', m.spo2);
  }

  const rechecksOf = (imei) => JSON.parse(watch(imei)?.rechecks ?? '{}');
  const saveRechecks = (imei, r) => db.run('UPDATE watches SET rechecks = ? WHERE imei = ?', JSON.stringify(r), imei);

  /** A loose strap gives wild numbers, so one very dangerous reading only starts
   *  a second measurement. The family is alerted if that one is dangerous too. */
  function checkReading(imei, kind, value, value2 = null) {
    const rechecks = rechecksOf(imei);
    const first = rechecks[kind];
    if (first && now() - first.at < RECHECK_AFTER - 5000) return;
    const { level } = rate(kind, value, value2);
    const text = value2 === null ? String(value) : `${value}/${value2}`;
    if (level === 'critical' && !first) {
      rechecks[kind] = { at: now(), text, asked: false };
    } else {
      if (level === 'critical') raiseHealth(imei, kind, text, 'confirmed');
      delete rechecks[kind];
    }
    saveRechecks(imei, rechecks);
  }

  function raiseHealth(imei, kind, text, certainty) {
    const recent = db.get("SELECT 1 FROM alerts WHERE imei = ? AND kind = 'health' AND detail LIKE ? AND at > ?",
      imei, `${kind}|%`, now() - HEALTH_REPEAT);
    if (!recent) raise(imei, 'health', { detail: `${kind}|${text}|${certainty}`, location: lastLocation(imei) });
  }

  /** Asks for the second reading, or alerts when it never came. */
  function followRechecks(imei) {
    const rechecks = rechecksOf(imei);
    let changed = false;
    for (const [kind, first] of Object.entries(rechecks)) {
      const age = now() - first.at;
      if (age >= RECHECK_LIMIT) {
        raiseHealth(imei, kind, first.text, 'single');
        delete rechecks[kind];
        changed = true;
      } else if (age >= RECHECK_AFTER && !first.asked) {
        hub.command(imei, kind);
        first.asked = true;
        changed = true;
      }
    }
    if (changed) saveRechecks(imei, rechecks);
  }

  /** Runs once in each minute: spoken reminders and automatic measurements. */
  function everyMinute(minute) {
    // A minute early: when the reminder fires, the watch shows an alarm that
    // must be stopped, and the message would be lost behind it.
    const local = new Date((minute + 1) * MIN + timezone * 60 * MIN);
    const time = local.toISOString().slice(11, 16);
    const day = local.getUTCDay() || 7;
    for (const w of db.all('SELECT * FROM watches WHERE owner_id IS NOT NULL')) {
      if (!online.has(w.imei)) continue;
      const due = JSON.parse(w.reminders).filter((r) => r.on && r.time === time && r.days.includes(day));
      if (w.reminders_spoken) for (const r of due) hub.speak(w.imei, r.kind, r.clip);
      if (w.measure_every) {
        // One at a time: they share the same sensor.
        const kind = ['heart_rate', null, 'blood_pressure', null, 'spo2'][minute % w.measure_every];
        if (kind) hub.command(w.imei, kind);
      }
    }
  }

  /** `speaking` holds a list for each watch: the first message is on its way or
   *  playing, the others wait for it. */
  function nextSpeech(imei) {
    const queue = speaking.get(imei);
    queue.shift();
    if (!queue.length) speaking.delete(imei);
  }

  function sendSpeech(imei) {
    const s = speaking.get(imei)?.[0];
    const send = online.get(imei);
    if (!s || !send || s.tries >= 3) {
      if (s) log(`SPEECH ${imei} packet ${s.index + 1} of ${s.packets.length} was not accepted`);
      return void (s && nextSpeech(imei));
    }
    s.tries++;
    s.sentAt = now();
    send(s.packets[s.index]);
  }

  function speechAnswered(imei, m) {
    const s = speaking.get(imei)?.[0];
    if (!s || s.playing || m.index !== s.index + 1) return;
    if (!m.ok) return sendSpeech(imei);
    s.index++;
    s.tries = 0;
    if (s.index < s.packets.length) return sendSpeech(imei);
    s.playing = now() + s.seconds * 1000 + 2000;
    log(`SPEECH ${imei} received by the watch`);
  }

  async function alarm(imei, m) {
    if (!m.alarm) return void (await resolveLocation(imei, m));
    const repeat = db.get('SELECT 1 FROM alerts WHERE imei = ? AND kind = ? AND at > ?', imei, m.alarm, now() - REPEAT_WINDOW);
    if (repeat) return void (await resolveLocation(imei, m, m.alarm === 'sos' || m.alarm === 'fall'));
    // The alert goes out first with the best position already known. A slow
    // lookup must never delay an SOS.
    const at = trustedTime(m.time);
    const fix = m.gps ? await resolveLocation(imei, m) : lastLocation(imei);
    raise(imei, m.alarm, { detail: m.alarm === 'other' ? m.alarmCode : null, location: fix });
    if (!m.gps) await resolveLocation(imei, m, m.alarm === 'sos' || m.alarm === 'fall');
    // Ask for a fresh fix so the family sees where the wearer is now.
    if (m.alarm === 'sos' || m.alarm === 'fall') {
      boostGps(imei);
      hub.command(imei, 'locate');
    }
  }

  /** The normal modes never use GPS. This turns it on for a few minutes, then
   *  `endBoost` puts the family's chosen mode back. */
  function boostGps(imei) {
    if (['gps', 'emergency'].includes(watch(imei).mode)) return;
    db.run('UPDATE watches SET gps_boost_until = ? WHERE imei = ?', now() + GPS_BOOST, imei);
    hub.command(imei, 'gps_boost');
  }

  function endBoost(imei) {
    const w = watch(imei);
    if (!w?.gps_boost_until || w.gps_boost_until > now()) return;
    db.run('UPDATE watches SET gps_boost_until = NULL WHERE imei = ?', imei);
    const boost = db.get("SELECT sends FROM commands WHERE imei = ? AND type = 'gps_boost' ORDER BY id DESC LIMIT 1", imei);
    if (boost?.sends) hub.command(imei, 'mode', { mode: w.mode ?? 'normal' });
  }

  /** Collects the packets of a voice message and joins them once all are here. */
  function saveVoice(imei, packet) {
    if (!packet) return log(`VOICE ${imei} packet could not be read`);
    const { stamp, total, index, data } = packet;
    if (db.get('SELECT 1 FROM voice WHERE imei = ? AND stamp = ?', imei, stamp)) return;
    db.run('INSERT OR REPLACE INTO voice_packets (imei, stamp, number, data, at) VALUES (?,?,?,?,?)', imei, stamp, index, data, now());
    const packets = db.all('SELECT data FROM voice_packets WHERE imei = ? AND stamp = ? AND number <= ? ORDER BY number', imei, stamp, total);
    if (packets.length < total) return;
    const { audio, seconds } = toAmrFile(Buffer.concat(packets.map((p) => p.data)));
    const { lastInsertRowid } = db.run('INSERT INTO voice (imei, stamp, audio, seconds, at) VALUES (?,?,?,?,?)', imei, stamp, audio, seconds, now());
    db.run('DELETE FROM voice_packets WHERE imei = ? AND stamp = ?', imei, stamp);
    log(`VOICE ${imei} saved, ${audio.length} bytes, ${seconds === null ? 'NOT RECOGNISED AS AMR' : `${seconds} s`}, starts ${audio.subarray(0, 16).toString('hex')}`);
    notify(imei, Number(lastInsertRowid), 'voice');
  }

  const journalOf = (id) => String(id % 1_000_000).padStart(6, '0');

  function flush(imei) {
    const send = online.get(imei);
    if (!send) return;
    for (const c of db.all("SELECT * FROM commands WHERE imei = ? AND state IN ('queued', 'sent') ORDER BY id", imei)) {
      const expires = EXPIRES[c.type];
      if (expires && c.created_at < now() - expires) {
        db.run("UPDATE commands SET state = 'done' WHERE id = ?", c.id);
      } else if (c.state === 'queued' || c.sent_at < now() - RESEND_AFTER) {
        if (c.sends >= MAX_SENDS) {
          db.run("UPDATE commands SET state = 'failed' WHERE id = ?", c.id);
          log(`UNCONFIRMED ${imei} never acknowledged ${c.type}`);
          continue;
        }
        send(encodeCommand(c.type, JSON.parse(c.params), imei, journalOf(c.id)));
        db.run("UPDATE commands SET state = 'sent', sends = sends + 1, sent_at = ? WHERE id = ?", now(), c.id);
      }
    }
  }

  const hub = {
    isOnline: (imei) => online.has(imei),
    lastLocation,
    checkZones,

    connected(imei, send) {
      db.run('INSERT INTO watches (imei, last_seen) VALUES (?, ?) ON CONFLICT(imei) DO UPDATE SET last_seen = excluded.last_seen', imei, now());
      online.set(imei, send);
      flush(imei);
    },

    disconnected(imei, send) {
      if (online.get(imei) !== send) return;
      online.delete(imei);
      speaking.delete(imei);
    },

    async message(imei, m) {
      db.run('INSERT INTO watches (imei, last_seen) VALUES (?, ?) ON CONFLICT(imei) DO UPDATE SET last_seen = excluded.last_seen', imei, now());
      switch (m.type) {
        case 'alarm':
          await alarm(imei, m);
          updateStatus(imei, m.status);
          break;
        case 'location':
          updateStatus(imei, m.status);
          await resolveLocation(imei, m);
          break;
        case 'heartbeat':
          if (m.steps !== null) saveSteps(imei, m.steps, m.status?.battery ?? null);
          updateStatus(imei, m.status);
          break;
        case 'audio':
          saveVoice(imei, m.packet);
          break;
        case 'health':
          saveHealth(imei, m);
          break;
        case 'audio_ack':
          speechAnswered(imei, m);
          break;
        case 'ack':
          for (const c of db.all("SELECT id FROM commands WHERE imei = ? AND state IN ('sent', 'failed')", imei)) {
            if (journalOf(c.id) === m.journal) db.run("UPDATE commands SET state = 'done' WHERE id = ?", c.id);
          }
          break;
      }
      endBoost(imei);
      flush(imei);
    },

    /** Queues a command. It goes out now if the watch is connected, else on its next login. */
    command(imei, type, params = {}) {
      db.run("UPDATE commands SET state = 'done' WHERE imei = ? AND type = ? AND state != 'done'", imei, type);
      db.run("INSERT INTO commands (imei, type, params, state, created_at) VALUES (?,?,?,'queued',?)",
        imei, type, JSON.stringify(params), now());
      flush(imei);
      return { sent: online.has(imei) };
    },

    locate(imei) {
      boostGps(imei);
      return hub.command(imei, 'locate');
    },

    setMode(imei, mode) {
      db.run('UPDATE watches SET mode = ?, gps_boost_until = NULL WHERE imei = ?', mode, imei);
      db.run("UPDATE commands SET state = 'done' WHERE imei = ? AND type = 'gps_boost' AND state != 'done'", imei);
      return hub.command(imei, 'mode', { mode });
    },

    /** The watch has three slots and calls them in order. The last one is the
     *  family's final number, or 911 if they chose that. */
    sendSosNumbers(imei) {
      const w = watch(imei);
      const last = w.last_call === '911' ? '911' : w.final_number;
      return hub.command(imei, 'sos_numbers', { numbers: [...JSON.parse(w.sos_numbers), last].filter(Boolean) });
    },

    /** Plays a spoken reminder on the watch: the caregiver's own recording, or
     *  else the standard one in the language of the owner's app. */
    speak(imei, kind, clip) {
      const w = watch(imei);
      if (!online.has(imei)) return { sent: false };
      const language = db.get('SELECT language FROM sessions WHERE user_id = ? ORDER BY last_used DESC LIMIT 1', w.owner_id)?.language ?? 'ar';
      const own = clip ? db.get('SELECT audio FROM clips WHERE id = ? AND imei = ?', clip, imei) : null;
      const audio = own ? Buffer.from(own.audio) : speech(kind, language);
      const queue = speaking.get(imei) ?? [];
      if (queue.length >= 10) return { sent: false };
      queue.push({ packets: encodeAudio('Awnak', audio), seconds: toAmrFile(audio).seconds, index: 0, tries: 0, sentAt: 0 });
      speaking.set(imei, queue);
      log(`SPEECH ${imei} ${kind} ${own ? 'own recording' : language}`);
      if (queue.length === 1) sendSpeech(imei);
      return { sent: true };
    },

    /** Called every few seconds. */
    tick() {
      const minute = Math.floor(now() / MIN);
      if (minute !== lastMinute) {
        if (lastMinute !== null) everyMinute(minute);
        lastMinute = minute;
      }
      for (const { imei } of db.all("SELECT imei FROM watches WHERE rechecks != '{}'")) followRechecks(imei);
      for (const [imei, [s]] of speaking) {
        if (s.playing) {
          if (now() < s.playing) continue;
          nextSpeech(imei);
          sendSpeech(imei);
        } else if (now() - s.sentAt > 10_000) sendSpeech(imei);
      }
      hub.remind();
    },

    /** Pushes an SOS, a fall or a dangerous reading again while nobody has marked it as seen. */
    remind() {
      REMIND_AFTER.forEach((after, i) => {
        for (const a of db.all(`SELECT * FROM alerts WHERE kind IN (${URGENT.map((k) => `'${k}'`).join()}) AND seen_at IS NULL AND repeats = ? AND at < ? AND at > ?`,
          i, now() - after, now() - 30 * MIN)) {
          db.run('UPDATE alerts SET repeats = ? WHERE id = ?', i + 1, a.id);
          notify(a.imei, a.id, a.kind, a.detail);
        }
      });
    },

    /** Command types in a given state: 'open' (waiting for the watch) or 'failed'. */
    commands: (imei, state) =>
      db.all(`SELECT DISTINCT type FROM commands WHERE imei = ? AND type != 'gps_boost' AND state IN (${state === 'open' ? "'queued', 'sent'" : "'failed'"})`, imei)
        .map((c) => c.type),

    /** Removes a wearer's data. A connected watch stays connected, unpaired. */
    forget(imei) {
      db.run('DELETE FROM watches WHERE imei = ?', imei);
      if (online.has(imei)) db.run('INSERT INTO watches (imei, last_seen) VALUES (?, ?)', imei, now());
    },

    purge() {
      const limit = now() - retentionDays * DAY;
      for (const t of ['locations', 'health', 'alerts', 'voice', 'reports']) db.run(`DELETE FROM ${t} WHERE at < ?`, limit);
      db.run("DELETE FROM commands WHERE state IN ('done', 'failed') AND created_at < ?", limit);
      db.run('DELETE FROM steps WHERE day < ?', localDay(limit, timezone));
      db.run('DELETE FROM invites WHERE expires_at < ?', now());
      db.run('DELETE FROM voice_packets WHERE at < ?', now() - DAY);
      db.run('DELETE FROM sessions WHERE last_used < ?', now() - 90 * DAY);
    },
  };
  return hub;
}
