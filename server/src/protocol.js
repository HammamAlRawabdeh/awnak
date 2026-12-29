// L16PRO wire protocol ("Protocol TCP IP V1.0"). Messages look like IWAPxx...#
// Strings here are latin1, so one character is one byte.

const MAX_BUFFER = 64 * 1024;

// These two carry binary data that may itself contain '#', so they are cut by
// their declared length instead of by the terminator.
const BINARY = {
  AP07: /^IWAP07,\d*,\d*,\d*,(\d{1,4}),/,
  APHD: /^IWAPHD,[^,#]*,\d*,\d*,[^,#]*,[^,#]*,[^,#]*,\d*,(\d{1,4}),/,
};

/** Splits a TCP stream into messages. Survives partial and joined packets. */
export class Framer {
  #buf = '';

  push(chunk) {
    this.#buf += chunk;
    const out = [];
    for (;;) {
      const start = this.#buf.indexOf('IW');
      if (start === -1) {
        this.#buf = this.#buf.endsWith('I') ? 'I' : '';
        break;
      }
      if (start > 0) this.#buf = this.#buf.slice(start);

      const end = this.#frameEnd();
      if (end === -1) break;
      out.push(this.#buf.slice(0, end));
      this.#buf = this.#buf.slice(end + 1);
    }
    if (this.#buf.length > MAX_BUFFER) this.#buf = '';
    return out;
  }

  #frameEnd() {
    const pattern = BINARY[this.#buf.slice(2, 6)];
    const header = pattern?.exec(this.#buf);
    if (header) {
      const end = header[0].length + Number(header[1]);
      if (this.#buf.length <= end) return -1;
      if (this.#buf[end] === '#') return end;
      // The declared length is wrong. The watch waits for our answer after each
      // packet, so what arrived up to the final '#' is the packet.
      const next = this.#buf.indexOf('#IWAP', header[0].length);
      if (next !== -1) return next;
      return this.#buf.endsWith('#') ? this.#buf.length - 1 : -1;
    }
    return this.#buf.indexOf('#');
  }
}

const GPS =
  /^(\d{6})([AV])(\d{2})(\d{2}\.\d+)([NS])(\d{3})(\d{2}\.\d+)([EW])(\d{3}\.\d)(\d{6})(\d{3}\.?\d{1,2})(\d{9,})/;

const round = (n) => Math.round(n * 1e6) / 1e6;
const int = (s) => (/^\s*\d+\s*$/.test(s ?? '') ? Number(s) : null);
/** A health value; blank and 0 both mean "no reading". */
const reading = (s) => int(s) || null;

/** 060 009 080 0 01 02 = signal, satellites, battery, space, state, mode */
function parseStatus(s) {
  const m = /^(\d{3})(\d{3})(\d{3})(?:\d{3}(\d{2}))?/.exec(s ?? '');
  if (!m) return null;
  return {
    signal: Number(m[1]),
    satellites: Number(m[2]),
    battery: Math.min(100, Number(m[3])),
    mode: m[4] === undefined ? null : Number(m[4]),
  };
}

function parseDeviceTime(ymd, hms) {
  const [y, mo, d] = ymd.match(/../g).map(Number);
  const [h, mi, s] = hms.match(/../g).map(Number);
  return Date.UTC(2000 + y, mo - 1, d, h, mi, s);
}

/** Strength is sent as 150 - |dBm|. */
const toDbm = (v) => Math.max(-120, Math.min(-10, Number(v) - 150));

// Matches on the MAC address, because network names can contain any separator.
function parseWifi(s) {
  return [...(s ?? '').matchAll(/((?:[0-9A-F]{2}[-:]){5}[0-9A-F]{2})\|(\d{1,3})/gi)].map((m) => ({
    mac: m[1].replaceAll('-', ':').toLowerCase(),
    dbm: toDbm(m[2]),
  }));
}

function parseGpsBlock(body) {
  const f = body.split(',');
  const [mcc, mnc, lac, cid] = f.slice(1, 5).map(int);
  const cells = mcc && lac !== null && cid ? [{ mcc, mnc: mnc ?? 0, lac, cid }] : [];
  const rest = f.slice(5);
  const m = GPS.exec(f[0]);
  if (!m) return { readable: false, gps: null, time: null, status: null, cells, rest };
  let lat = Number(m[3]) + Number(m[4]) / 60;
  let lon = Number(m[6]) + Number(m[7]) / 60;
  if (m[5] === 'S') lat = -lat;
  if (m[8] === 'W') lon = -lon;
  const valid = m[2] === 'A' && (lat !== 0 || lon !== 0) && Math.abs(lat) <= 90 && Math.abs(lon) <= 180;
  return {
    readable: true,
    gps: valid ? { lat: round(lat), lon: round(lon), speed: Number(m[9]) } : null,
    time: parseDeviceTime(m[1], m[10]),
    status: parseStatus(m[12]),
    cells,
    rest,
  };
}

function parseCells(f) {
  const count = int(f[2]) ?? 0;
  const mcc = int(f[3]);
  const mnc = int(f[4]) ?? 0;
  const cells = [];
  for (const part of f.slice(5, 5 + count)) {
    const [lac, cid, strength] = part.split('|');
    if (mcc && int(lac) !== null && int(cid)) {
      cells.push({ mcc, mnc, lac: int(lac), cid: int(cid), ...(int(strength) !== null && { dbm: toDbm(strength) }) });
    }
  }
  return cells;
}

/** 20140818064408,6,1,1024,<binary>: time, packet count, packet number, length */
function parseAudio(body, f) {
  const m = /^(\d+),(\d+),(\d+),\d*,/.exec(body);
  const total = Number(m?.[2]);
  const index = Number(m?.[3]);
  const usable = m && index >= 1 && index <= total && total <= 500;
  return {
    type: 'audio', code: 'AP07', fields: f.slice(0, 3),
    packet: usable ? { stamp: m[1], total, index, data: Buffer.from(body.slice(m[0].length), 'latin1') } : null,
  };
}

const ALARMS = { '01': 'sos', '03': 'not_worn', '05': 'fall', '06': 'fall' };

/** Turns one message (without its final '#') into an object with a `type`. */
export function parse(msg) {
  const code = msg.slice(2, 6);
  const body = msg.slice(6).replace(/^,/, '');
  const f = body.split(',');

  switch (code) {
    case 'AP00': {
      // The L16S firmware adds its version: IWAP00<IMEI>,L16S_ZX53_ZX_EN_V1.37
      const imei = /^\d{10,16}$/.exec(f[0].trim())?.[0];
      return imei ? { type: 'login', code, imei } : { type: 'invalid', code };
    }
    case 'AP01': {
      const { rest, readable, ...location } = parseGpsBlock(body);
      const wifi = parseWifi(rest.join(','));
      if (!readable && !location.cells.length && !wifi.length) return { type: 'invalid', code };
      return { type: 'location', code, ...location, wifi };
    }
    case 'AP02':
      return { type: 'location', code, gps: null, time: null, status: null, cells: parseCells(f), wifi: parseWifi(body) };
    case 'AP03':
      return { type: 'heartbeat', code, status: parseStatus(f[0]), steps: int(f[1]) };
    case 'AP10': {
      const { rest, readable, ...location } = parseGpsBlock(body);
      const alarmCode = (rest[0] ?? '').trim();
      // An alarm we cannot fully read still alerts. Missing an SOS is worse.
      const none = alarmCode === '00' || (alarmCode === '' && readable);
      const alarm = none ? null : (ALARMS[alarmCode] ?? 'other');
      return { type: 'alarm', code, ...location, alarm, alarmCode, wifi: parseWifi(rest.slice(1).join(',')) };
    }
    case 'AP49':
      return { type: 'health', code, heartRate: reading(f[0]) };
    case 'APHT':
      return { type: 'health', code, heartRate: reading(f[0]), systolic: reading(f[1]), diastolic: reading(f[2]) };
    case 'APHP':
      return {
        type: 'health', code,
        heartRate: reading(f[0]), systolic: reading(f[1]), diastolic: reading(f[2]), spo2: reading(f[3]),
      };
    case 'AP50':
      return { type: 'temperature', code };
    case 'AP07':
      return parseAudio(body, f);
    case 'APHD':
      return { type: 'ecg', code };
  }
  if (code === 'AP28') {
    // name, extra data, packets, packet number, 1 = received
    const [index, ok] = f.slice(-2).map((s) => s.trim());
    return { type: 'audio_ack', code, index: Number(index), ok: ok === '1' };
  }
  if (/^AP(12|14|16|17|20|31|33|34|76|77|84|85|86|87|XL|XY|XT|XZ)$/.test(code)) {
    return { type: 'ack', code, journal: f[0].trim() };
  }
  return { type: 'unknown', code };
}

const stamp = (ms) => new Date(ms).toISOString().replace(/\D/g, '').slice(0, 14);

/** The reply the watch expects, or null. Never answer an ack or an unknown
 *  code: "IWBP17#" would be a factory reset. */
export function replyTo(p, { now = Date.now(), timezone = 3 } = {}) {
  switch (p.type) {
    case 'login':
      return `IWBP00,${stamp(now)},${timezone}#`;
    case 'audio':
      return `IWBP07,${p.fields.join(',')},1#`;
    case 'ack':
    case 'audio_ack':
    case 'unknown':
      return null;
  }
  // Malformed messages are acknowledged too, or the watch resends them forever.
  return p.code === 'AP00' ? null : `IWB${p.code.slice(1)}#`;
}

export const MODES = ['normal', 'saving', 'gps', 'emergency'];

/** How easily the watch reports a fall. It numbers them from 1, and 3 is the most sensitive. */
export const FALL_LEVELS = ['off', 'low', 'medium', 'high'];

/** In the order the watch numbers them. */
export const REMINDERS = ['medicine', 'water', 'move'];

/** Names are UTF-16LE in hex: the document's D3590D54 is "姓名". */
const contact = (c) => (c ? `${Buffer.from(c.name, 'utf16le').toString('hex').toUpperCase()}|${c.number}` : '');

const COMMANDS = {
  locate: () => ['BP16'],
  heart_rate: () => ['BPXL'],
  blood_pressure: () => ['BPXY'],
  spo2: () => ['BPXZ'],
  sos_numbers: ({ numbers }) => ['BP12', [0, 1, 2].map((i) => numbers[i] ?? '').join(',')],
  contacts: ({ contacts }) => ['BP14', Array.from({ length: 10 }, (_, i) => contact(contacts[i])).join(',')],
  contacts_only: ({ on }) => ['BP84', on ? '1' : '0'],
  reminders: ({ reminders }) => ['BP85', reminders.length
    ? `1,${reminders.length},${reminders.map((r) => `${r.time.replace(':', '')},${r.days.join('')},${r.on ? 1 : 0},${REMINDERS.indexOf(r.kind) + 1}`).join('@')}`
    : '0,0'],
  fall_switch: ({ on }) => ['BP76', on ? '1' : '0'],
  fall_level: ({ level }) => ['BP77', String(FALL_LEVELS.indexOf(level))],
  gps_boost: () => ['BP33', '3'],
  mode: ({ mode }) =>
    ({
      normal: ['BP33', '1'], // every 15 min, Wi-Fi and cell only
      saving: ['BP33', '2'], // every 60 min, Wi-Fi and cell only
      emergency: ['BP33', '3'], // every minute, with GPS
      gps: ['BP34', '8,300,1'], // every 5 min, with GPS
    })[mode],
};

/** The packets of a voice message to the watch. It answers each one with AP28. */
export function encodeAudio(sender, audio) {
  const name = Buffer.from(sender, 'utf16le').toString('hex').toUpperCase();
  const total = Math.ceil(audio.length / 1024);
  return Array.from({ length: total }, (_, i) => {
    const data = audio.subarray(i * 1024, (i + 1) * 1024);
    return `IWBP28,${name},0000,${total},${i + 1},${data.length},${data.toString('latin1')}#`;
  });
}

export const isCommand = (type) => Object.hasOwn(COMMANDS, type);

export function encodeCommand(type, params, imei, journal) {
  const [code, args] = COMMANDS[type](params ?? {});
  return `IW${code},${imei},${journal}${args === undefined ? '' : `,${args}`}#`;
}
