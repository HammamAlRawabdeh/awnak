import http from 'node:http';
import { activity } from './activity.js';
import { checkPassword, createLimiter, hashPassword, hashToken, newCode, newToken } from './auth.js';
import { deletePage, privacyPage } from './pages.js';
import { rate } from './health.js';
import { toAmrFile } from './amr.js';
import { FALL_LEVELS, MODES, REMINDERS } from './protocol.js';

const HOUR = 60 * 60_000;
const DAY = 24 * HOUR;
const EMERGENCY = /^(\+?962)?(911|112|999)$/;
const ROLES = ['view', 'full'];
const MAX_CLIP = 12; // seconds of speech in a caregiver's own reminder message
const MEASURE = ['locate', 'heart_rate', 'blood_pressure', 'spo2'];

class ApiError extends Error {
  constructor(status, code) {
    super(code);
    this.status = status;
    this.code = code;
  }
}
const check = (ok, status, code) => {
  if (!ok) throw new ApiError(status, code);
};

async function readJson(req, limit = 10_000) {
  let body = '';
  for await (const chunk of req) {
    body += chunk;
    check(body.length <= limit, 413, 'too_large');
  }
  try {
    const data = JSON.parse(body || '{}');
    check(data && typeof data === 'object' && !Array.isArray(data), 400, 'bad_json');
    return data;
  } catch {
    throw new ApiError(400, 'bad_json');
  }
}

const text = (v, max) => (typeof v === 'string' ? v.trim().slice(0, max) : '');

const phone = (v) => {
  const n = text(v, 30).replace(/[\s()-]/g, '');
  check(!n || /^\+?\d{3,15}$/.test(n), 400, 'bad_number');
  // 911 is only reachable through the "last call" choice, never by accident.
  check(!EMERGENCY.test(n), 400, 'emergency_number');
  return n;
};

export function createApi({ db, hub, push, contactEmail = '', retentionDays = 30, timezone = 3, trustProxy = false, log = () => {} }) {
  const ipLimit = createLimiter(30, 15 * 60_000);
  const loginLimit = createLimiter(10, 15 * 60_000);
  const pairLimit = createLimiter(10, 60 * 60_000);

  const clientIp = (req) =>
    (trustProxy && String(req.headers['x-forwarded-for'] ?? '').split(',').at(-1).trim()) || req.socket.remoteAddress;

  const credentials = (b) => ({
    email: text(b.email, 200).toLowerCase(),
    password: typeof b.password === 'string' ? b.password.slice(0, 200) : '',
  });

  const publicUser = (u) => ({ email: u.email, name: u.name });

  function startSession(user, language) {
    const token = newToken();
    db.run('INSERT INTO sessions (token_hash, user_id, language, last_used) VALUES (?,?,?,?)',
      hashToken(token), user.id, language === 'ar' ? 'ar' : 'en', Date.now());
    return { token, user: publicUser(user) };
  }

  const alertsOf = (imei, limit) =>
    db.all(`SELECT id, kind, detail, lat, lon, location_at AS locationAt, at, seen_at AS seenAt, seen_by AS seenBy
            FROM alerts WHERE imei = ? ORDER BY at DESC, id DESC LIMIT ?`, imei, limit);

  /** 'owner', 'full' (may change settings), 'view' (may only look) or undefined. */
  const roleOf = (w, user) =>
    w.owner_id === user.id ? 'owner' : db.get('SELECT role FROM caregivers WHERE imei = ? AND user_id = ?', w.imei, user.id)?.role;

  const caregiversOf = (w) => [
    ...db.all("SELECT id, name, email, 'owner' AS role FROM users WHERE id = ?", w.owner_id),
    ...db.all('SELECT u.id, u.name, u.email, c.role FROM caregivers c JOIN users u ON u.id = c.user_id WHERE c.imei = ? ORDER BY u.name', w.imei),
  ];

  function view(w, user) {
    const role = roleOf(w, user);
    const health = {};
    for (const kind of ['heart_rate', 'blood_pressure', 'spo2']) {
      const r = db.get('SELECT value, value2, at FROM health WHERE imei = ? AND kind = ? ORDER BY at DESC, id DESC LIMIT 1', w.imei, kind);
      health[kind] = r ? { ...r, ...rate(kind, r.value, r.value2) } : null;
    }
    return {
      imei: w.imei,
      name: w.name,
      online: hub.isOnline(w.imei),
      lastSeen: w.last_seen,
      battery: w.battery,
      steps: w.steps === null ? null : { value: w.steps, at: w.steps_at },
      location: hub.lastLocation(w.imei) ?? null,
      health,
      report: w.report_at === null ? null : { at: w.report_at, gps: w.report_gps === 1 },
      voice: db.all('SELECT id, seconds, at, heard_at AS heardAt FROM voice WHERE imei = ? ORDER BY at DESC, id DESC LIMIT 50', w.imei),
      role,
      caregivers: caregiversOf(w).map(({ email, ...c }) => ({ ...c, me: c.id === user.id, email: role === 'owner' ? email : null })),
      phone: w.phone,
      sosNumbers: JSON.parse(w.sos_numbers),
      finalNumber: w.final_number,
      lastCall: w.last_call,
      contacts: JSON.parse(w.contacts),
      contactsOnly: w.contacts_only === 1,
      reminders: JSON.parse(w.reminders),
      remindersSpoken: w.reminders_spoken === 1,
      measureEvery: w.measure_every,
      fallLevel: w.fall_level,
      zones: db.all('SELECT id, name, lat, lon, radius, inside FROM zones WHERE imei = ? ORDER BY id', w.imei)
        .map((z) => ({ ...z, inside: z.inside === null ? null : z.inside === 1 })),
      mode: w.mode,
      pending: hub.commands(w.imei, 'open'),
      failed: hub.commands(w.imei, 'failed'),
      alerts: alertsOf(w.imei, 50),
    };
  }

  function removeWatches(userId) {
    for (const { imei } of db.all('SELECT imei FROM watches WHERE owner_id = ?', userId)) hub.forget(imei);
  }

  async function deleteUser(user, password) {
    check(await checkPassword(password, user.password), 403, 'wrong_password');
    db.tx(() => {
      removeWatches(user.id);
      db.run('DELETE FROM users WHERE id = ?', user.id);
    });
  }

  const open = {
    'POST /api/signup': async (b, req) => {
      check(ipLimit(clientIp(req)), 429, 'too_many_attempts');
      const { email, password } = credentials(b);
      const name = text(b.name, 80);
      check(/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email), 400, 'bad_email');
      check(password.length >= 8, 400, 'short_password');
      check(name, 400, 'name_required');
      const hash = await hashPassword(password);
      check(!db.get('SELECT 1 FROM users WHERE email = ?', email), 409, 'email_taken');
      const { lastInsertRowid } = db.run('INSERT INTO users (email, name, password, created_at) VALUES (?,?,?,?)', email, name, hash, Date.now());
      return startSession({ id: lastInsertRowid, email, name }, b.language);
    },
    'POST /api/login': async (b, req) => {
      const { email, password } = credentials(b);
      check(ipLimit(clientIp(req)) && loginLimit(email), 429, 'too_many_attempts');
      const user = db.get('SELECT * FROM users WHERE email = ?', email);
      // Hash either way, so timing does not reveal which emails exist.
      const ok = user ? await checkPassword(password, user.password) : (await hashPassword(password), false);
      check(ok, 401, 'wrong_login');
      return startSession(user, b.language);
    },
    // Google Play requires a way to delete an account without the app.
    'POST /api/delete-account': async (b, req) => {
      const { email, password } = credentials(b);
      check(ipLimit(clientIp(req)) && loginLimit(email), 429, 'too_many_attempts');
      const user = db.get('SELECT * FROM users WHERE email = ?', email);
      check(user, 403, 'wrong_password');
      await deleteUser(user, password);
      return {};
    },
  };

  const signedIn = {
    'GET /api/me': async (_, { user }) => ({ user: publicUser(user), push: push.enabled }),
    'POST /api/logout': async (_, { session }) => {
      db.run('DELETE FROM sessions WHERE token_hash = ?', session.token_hash);
      return {};
    },
    'POST /api/push-token': async (b, { session }) => {
      const token = text(b.token, 4096) || null;
      if (token) db.run('UPDATE sessions SET push_token = NULL WHERE push_token = ?', token);
      db.run('UPDATE sessions SET push_token = ?, language = ? WHERE token_hash = ?', token, b.language === 'ar' ? 'ar' : 'en', session.token_hash);
      return {};
    },
    'GET /api/watches': async (_, { user }) => ({
      watches: db.all(`SELECT * FROM watches WHERE owner_id = ? OR imei IN (SELECT imei FROM caregivers WHERE user_id = ?) ORDER BY imei`,
        user.id, user.id).map((w) => view(w, user)),
    }),
    'POST /api/watches': async (b, { user }) => {
      check(pairLimit(user.id), 429, 'too_many_attempts');
      const imei = text(b.imei, 40).replace(/\D/g, '');
      const name = text(b.name, 80);
      check(/^\d{15}$/.test(imei), 400, 'bad_imei');
      check(name, 400, 'name_required');
      db.run('INSERT INTO watches (imei) VALUES (?) ON CONFLICT(imei) DO NOTHING', imei);
      const w = db.get('SELECT * FROM watches WHERE imei = ?', imei);
      check(!w.owner_id || w.owner_id === user.id, 409, 'watch_taken');
      if (!w.owner_id) {
        // Nothing recorded before pairing is shown to the new owner.
        for (const t of ['locations', 'health', 'alerts', 'voice', 'voice_packets', 'clips', 'reports', 'steps']) db.run(`DELETE FROM ${t} WHERE imei = ?`, imei);
      }
      db.run('UPDATE watches SET owner_id = ?, name = ? WHERE imei = ?', user.id, name, imei);
      return { watch: view(db.get('SELECT * FROM watches WHERE imei = ?', imei), user) };
    },
    'POST /api/join': async (b, { user }) => {
      check(pairLimit(user.id), 429, 'too_many_attempts');
      const hash = hashToken(text(b.code, 40).toUpperCase().replace(/[^A-Z0-9]/g, ''));
      const invite = db.get('SELECT * FROM invites WHERE code_hash = ? AND expires_at > ?', hash, Date.now());
      check(invite, 404, 'bad_code');
      const w = db.get('SELECT * FROM watches WHERE imei = ?', invite.imei);
      check(!roleOf(w, user), 409, 'already_joined');
      db.tx(() => {
        db.run('DELETE FROM invites WHERE code_hash = ?', hash); // works once
        db.run('INSERT INTO caregivers (imei, user_id, role) VALUES (?,?,?)', w.imei, user.id, invite.role);
      });
      return { watch: view(w, user) };
    },
  };

  const VIEW = new Set(['DELETE ', 'GET /activity', 'GET /voice/:id', 'GET /clips/:id', 'POST /voice/:id/heard', 'POST /alerts/seen']);
  const OWNER = new Set(['POST /invites', 'PATCH /caregivers/:id', 'DELETE /caregivers/:id']);
  const allowedTo = (role, key) => role === 'owner' || VIEW.has(key) || (role === 'full' && !OWNER.has(key));

  const clipOf = (w, id) => (Number.isInteger(id) ? db.get('SELECT id, audio FROM clips WHERE id = ? AND imei = ?', id, w.imei) : undefined);

  const onWatch = {
    'PATCH ': async (b, w) => {
      const name = text(b.name, 80);
      check(name, 400, 'name_required');
      db.run('UPDATE watches SET name = ? WHERE imei = ?', name, w.imei);
      return {};
    },
    // The owner removes the watch and its data. Anyone else only leaves.
    'DELETE ': async (_, w, __, user) => {
      if (w.owner_id === user.id) hub.forget(w.imei);
      else db.run('DELETE FROM caregivers WHERE imei = ? AND user_id = ?', w.imei, user.id);
      return {};
    },
    'POST /commands': async (b, w) => {
      check(MEASURE.includes(b.type), 400, 'bad_command');
      return b.type === 'locate' ? hub.locate(w.imei) : hub.command(w.imei, b.type);
    },
    'PUT /sos-numbers': async (b, w) => {
      check(Array.isArray(b.numbers) && b.numbers.length <= 3, 400, 'bad_number');
      const numbers = b.numbers.map(phone);
      const family = numbers.slice(0, 2).filter(Boolean);
      // Version 1.1 of the app sends three numbers and no final one.
      const final = (b.finalNumber === undefined ? numbers[2] : phone(b.finalNumber)) || null;
      const last = b.lastCall ?? w.last_call;
      check(['number', '911'].includes(last), 400, 'bad_number');
      check(last !== '911' || family.length, 400, 'family_first');
      db.run('UPDATE watches SET sos_numbers = ?, final_number = ?, last_call = ? WHERE imei = ?', JSON.stringify(family), final, last, w.imei);
      return hub.sendSosNumbers(w.imei);
    },
    'PUT /phone': async (b, w) => {
      db.run('UPDATE watches SET phone = ? WHERE imei = ?', phone(b.phone) || null, w.imei);
      return {};
    },
    'PUT /contacts': async (b, w) => {
      check(Array.isArray(b.contacts) && b.contacts.length <= 10, 400, 'bad_contact');
      const contacts = b.contacts.map((c) => ({ name: text(c?.name, 20), number: phone(c?.number) }));
      check(contacts.every((c) => c.name && c.number), 400, 'bad_contact');
      const only = b.contactsOnly === true;
      db.run('UPDATE watches SET contacts = ?, contacts_only = ? WHERE imei = ?', JSON.stringify(contacts), only ? 1 : 0, w.imei);
      if (only !== (w.contacts_only === 1)) hub.command(w.imei, 'contacts_only', { on: only });
      return hub.command(w.imei, 'contacts', { contacts });
    },
    'PUT /reminders': async (b, w) => {
      check(Array.isArray(b.reminders) && b.reminders.length <= 10, 400, 'bad_reminder');
      const reminders = b.reminders.map((r) => ({
        time: text(r?.time, 5), kind: r?.kind, label: text(r?.label, 60), on: r?.on !== false,
        clip: clipOf(w, r?.clip)?.id ?? null,
        days: [...new Set(Array.isArray(r?.days) ? r.days : [])].sort(),
      }));
      check(reminders.every((r) => /^([01]\d|2[0-3]):[0-5]\d$/.test(r.time) && REMINDERS.includes(r.kind)
        && r.days.length && r.days.every((d) => Number.isInteger(d) && d >= 1 && d <= 7)), 400, 'bad_reminder');
      const spoken = typeof b.spoken === 'boolean' ? b.spoken : w.reminders_spoken === 1;
      db.run('UPDATE watches SET reminders = ?, reminders_spoken = ? WHERE imei = ?', JSON.stringify(reminders), spoken ? 1 : 0, w.imei);
      const used = reminders.map((r) => r.clip).filter(Boolean);
      db.run(`DELETE FROM clips WHERE imei = ? AND at < ? AND id NOT IN (${used.join()})`, w.imei, Date.now() - HOUR);
      return hub.command(w.imei, 'reminders', { reminders });
    },
    'POST /speak': async (b, w) => {
      check(REMINDERS.includes(b.kind), 400, 'bad_reminder');
      return hub.speak(w.imei, b.kind, b.clip);
    },
    // A caregiver's own message. It is kept once a reminder uses it.
    'POST /clips': async (b, w) => {
      const { audio, seconds } = toAmrFile(Buffer.from(typeof b.audio === 'string' ? b.audio : '', 'base64'));
      check(seconds && audio.subarray(0, 6).toString() === '#!AMR\n' && seconds <= MAX_CLIP, 400, 'bad_recording');
      check(db.get('SELECT count(*) AS n FROM clips WHERE imei = ? AND at > ?', w.imei, Date.now() - HOUR).n < 60, 429, 'too_many_tries');
      return { id: Number(db.run('INSERT INTO clips (imei, audio, seconds, at) VALUES (?,?,?,?)', w.imei, audio, seconds, Date.now()).lastInsertRowid) };
    },
    'GET /clips/:id': async (_, w, id) => {
      const clip = clipOf(w, id);
      check(clip, 404, 'not_found');
      return Buffer.from(clip.audio);
    },
    'PUT /measure-every': async (b, w) => {
      check([0, 60, 180, 360].includes(b.minutes), 400, 'bad_interval');
      db.run('UPDATE watches SET measure_every = ? WHERE imei = ?', b.minutes, w.imei);
      return {};
    },
    'PUT /fall': async (b, w) => {
      check(FALL_LEVELS.includes(b.level), 400, 'bad_level');
      db.run('UPDATE watches SET fall_level = ? WHERE imei = ?', b.level, w.imei);
      if (b.level === 'off') { // an older level still on its way no longer matters
        db.run("UPDATE commands SET state = 'done' WHERE imei = ? AND type = 'fall_level'", w.imei);
        return hub.command(w.imei, 'fall_switch', { on: false });
      }
      hub.command(w.imei, 'fall_switch', { on: true });
      return hub.command(w.imei, 'fall_level', { level: b.level });
    },
    'POST /zones': async (b, w) => {
      const zone = { name: text(b.name, 40), lat: Number(b.lat), lon: Number(b.lon), radius: Math.round(Number(b.radius)) };
      check(zone.name && Math.abs(zone.lat) <= 90 && Math.abs(zone.lon) <= 180 && zone.radius >= 100 && zone.radius <= 5000, 400, 'bad_zone');
      check(db.get('SELECT count(*) AS n FROM zones WHERE imei = ?', w.imei).n < 5, 400, 'too_many_zones');
      db.run('INSERT INTO zones (imei, name, lat, lon, radius) VALUES (?,?,?,?,?)', w.imei, zone.name, zone.lat, zone.lon, zone.radius);
      const last = hub.lastLocation(w.imei);
      if (last && last.at > Date.now() - 60 * 60_000) hub.checkZones(w.imei, last);
      return {};
    },
    'DELETE /zones/:id': async (_, w, id) => {
      db.run('DELETE FROM zones WHERE id = ? AND imei = ?', id, w.imei);
      return {};
    },
    'GET /activity': async (_, w) => ({ days: activity(db, w.imei, Date.now(), timezone) }),
    'POST /invites': async (b, w) => {
      check(ROLES.includes(b.role), 400, 'bad_role');
      const code = newCode();
      const expiresAt = Date.now() + DAY;
      db.run('INSERT INTO invites (code_hash, imei, role, expires_at) VALUES (?,?,?,?)', hashToken(code), w.imei, b.role, expiresAt);
      return { code, expiresAt };
    },
    'PATCH /caregivers/:id': async (b, w, id) => {
      check(ROLES.includes(b.role), 400, 'bad_role');
      db.run('UPDATE caregivers SET role = ? WHERE imei = ? AND user_id = ?', b.role, w.imei, id);
      return {};
    },
    'DELETE /caregivers/:id': async (_, w, id) => {
      db.run('DELETE FROM caregivers WHERE imei = ? AND user_id = ?', w.imei, id);
      return {};
    },
    'PUT /mode': async (b, w) => {
      check(MODES.includes(b.mode), 400, 'bad_mode');
      return hub.setMode(w.imei, b.mode);
    },
    'GET /voice/:id': async (_, w, id) => {
      const v = db.get('SELECT audio FROM voice WHERE id = ? AND imei = ?', id, w.imei);
      check(v, 404, 'not_found');
      return Buffer.from(v.audio);
    },
    'POST /voice/:id/heard': async (_, w, id) => {
      db.run('UPDATE voice SET heard_at = ? WHERE id = ? AND imei = ? AND heard_at IS NULL', Date.now(), id, w.imei);
      return {};
    },
    'POST /alerts/seen': async (_, w, __, user) => {
      db.run('UPDATE alerts SET seen_at = ?, seen_by = ? WHERE imei = ? AND seen_at IS NULL', Date.now(), user.name, w.imei);
      return {};
    },
  };

  function authenticate(req) {
    const token = /^Bearer (.+)$/.exec(req.headers.authorization ?? '')?.[1];
    const session = token && db.get('SELECT * FROM sessions WHERE token_hash = ?', hashToken(token));
    check(session, 401, 'signed_out');
    db.run('UPDATE sessions SET last_used = ? WHERE token_hash = ?', Date.now(), session.token_hash);
    return { session, user: db.get('SELECT * FROM users WHERE id = ?', session.user_id) };
  }

  async function route(req, path) {
    const key = `${req.method} ${path}`;
    if (open[key]) return open[key](await readJson(req), req);
    const who = authenticate(req);
    const body = await readJson(req, path.endsWith('/clips') ? 40_000 : undefined);
    if (signedIn[key]) return signedIn[key](body, who);
    const m = /^\/api\/watches\/(\d+)(\/.*)?$/.exec(path);
    const id = Number(/^\/[a-z]+\/(\d{1,15})/.exec(m?.[2] ?? '')?.[1]);
    const action = `${req.method} ${(m?.[2] ?? '').replace(/^(\/[a-z]+)\/\d{1,15}/, '$1/:id')}`;
    check(m && Object.hasOwn(onWatch, action), 404, 'not_found');
    const w = db.get('SELECT * FROM watches WHERE imei = ?', m[1]);
    const role = w && roleOf(w, who.user);
    check(role, 404, 'not_found');
    check(allowedTo(role, action), 403, 'view_only');
    return onWatch[action](body, w, id, who.user);
  }

  const pages = {
    '/privacy': () => privacyPage({ contactEmail, retentionDays }),
    '/delete-account': () => deletePage({ contactEmail }),
  };

  return http.createServer(async (req, res) => {
    const path = req.url.split('?')[0];
    const send = (status, type, body) => {
      res.writeHead(status, { 'content-type': type, 'cache-control': 'no-store', 'x-content-type-options': 'nosniff' });
      res.end(body);
    };
    if (req.method === 'GET' && path === '/health') return send(200, 'text/plain', 'ok');
    if (req.method === 'GET' && pages[path]) return send(200, 'text/html; charset=utf-8', pages[path]());
    try {
      const result = await route(req, path);
      if (Buffer.isBuffer(result)) send(200, 'audio/amr', result);
      else send(200, 'application/json', JSON.stringify(result));
    } catch (e) {
      if (!(e instanceof ApiError)) log(`ERROR ${req.method} ${path} ${e.stack}`);
      send(e.status ?? 500, 'application/json', JSON.stringify({ error: e.code && e instanceof ApiError ? e.code : 'server_error' }));
    }
  });
}
