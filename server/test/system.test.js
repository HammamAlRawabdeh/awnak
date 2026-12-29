// Runs the real TCP and HTTP servers and plays both the watch and the app.
import test from 'node:test';
import assert from 'node:assert/strict';
import { rmSync } from 'node:fs';
import net from 'node:net';
import { generateKeyPairSync } from 'node:crypto';
import { DatabaseSync } from 'node:sqlite';
import { toAmrFile } from '../src/amr.js';
import { openDb } from '../src/db.js';
import { createHub } from '../src/hub.js';
import { IMEI, gps, setup, until } from './setup.js';
import { createPush } from '../src/push.js';
import { createGeolocator } from '../src/geolocate.js';

test('from pairing to SOS', async (t) => {
  const s = await setup(t);
  const token = await s.signup('a@example.com');
  assert.equal((await s.call('POST', '/api/watches', { imei: IMEI, name: 'Mama' }, token)).status, 200);
  const view = async () => (await s.call('GET', '/api/watches', null, token)).watches[0];
  assert.equal((await view()).online, false);

  const w = await s.watch();
  await w.wait(/^IWBP00,\d{14},3#/);
  w.send(`IWAP01${gps()},#IWAP03,06000908000102,5555,30#IWAPHP,60,130,85,95,,,,,,,,,#`);
  await w.wait(/IWBP01#IWBP03#IWBPHP#/);
  const v = await until(async () => { const x = await view(); return x.health.spo2 && x; }, 'health');
  assert.equal(v.online, true);
  assert.equal(v.battery, 80);
  assert.equal(v.steps.value, 5555);
  assert.equal(v.location.source, 'gps');
  assert.ok(Math.abs(v.location.lat - 31.9539) < 1e-4 && Math.abs(v.location.lon - 35.9106) < 1e-4);
  assert.deepEqual([v.health.blood_pressure.value, v.health.blood_pressure.value2], [130, 85]);

  // The watch repeats an alarm until it hears back: one alert, one push.
  w.send(`IWAP10${gps()},01,en,00,#`);
  w.send(`IWAP10${gps()},01,en,00,#`);
  await w.wait(/IWBP10#[^]*IWBP10#/);
  const locate = await w.wait(new RegExp(`IWBP16,${IMEI},(\\d{6})#`));
  assert.deepEqual(s.pushed.map((x) => [x.kind, x.name]), [['sos', 'Mama']]);
  assert.ok((await view()).pending.includes('locate'));
  w.send(`IWAP16,${locate[1]}#`);
  await until(async () => !(await view()).pending.length, 'ack');
  const [alert] = (await view()).alerts;
  assert.ok(alert.lat && !alert.seenAt);
  await s.call('POST', `/api/watches/${IMEI}/alerts/seen`, {}, token);
  assert.ok((await view()).alerts[0].seenAt);

  w.socket.destroy();
  await until(async () => !(await view()).online, 'offline');
});

test('SOS without GPS goes out at once with the last known place', async (t) => {
  let release;
  const s = await setup(t, { geolocate: () => new Promise((r) => { release = r; }) });
  const token = await s.signup('a@example.com');
  await s.call('POST', '/api/watches', { imei: IMEI, name: 'Mama' }, token);
  const w = await s.watch();
  w.send(`IWAP01${gps()},#`);
  w.send(`IWAP10${gps('V')},01,en,00,#`);
  await until(() => s.pushed.length === 1 && release, 'push before the lookup finishes');
  const view = async () => (await s.call('GET', '/api/watches', null, token)).watches[0];
  assert.ok((await view()).alerts[0].lat);
  release({ lat: 32, lon: 36, accuracy: 40 });
  await until(async () => (await view()).location.source === 'network', 'network position');
});

test('settings wait for an offline watch, are retried, then reported as unconfirmed', async (t) => {
  const s = await setup(t);
  const token = await s.signup('a@example.com');
  await s.call('POST', '/api/watches', { imei: IMEI, name: 'Mama' }, token);
  const url = `/api/watches/${IMEI}`;
  assert.equal((await s.call('PUT', `${url}/sos-numbers`, { numbers: ['abc'] }, token)).status, 400);
  assert.equal((await s.call('PUT', `${url}/sos-numbers`, { numbers: ['0790000001'] }, token)).sent, false);
  await s.call('PUT', `${url}/sos-numbers`, { numbers: ['079 000 0002', '', '+962790000003'] }, token);
  await s.call('POST', `${url}/commands`, { type: 'locate' }, token);
  s.clock.offset += 11 * 60_000; // "locate" is stale by now

  const w = await s.watch();
  await w.wait(/IWBP12,\d+,\d{6},0790000002,\+962790000003,#/);
  assert.ok(!w.got.includes('0790000001') && !w.got.includes('BP16'));
  for (let i = 0; i < 6; i++) {
    s.clock.offset += 31_000;
    w.send('IWAP49,70#');
    await until(() => w.got.split('IWBP49#').length === i + 2, 'reply');
    await new Promise((r) => setTimeout(r, 20));
  }
  assert.equal(w.got.split('IWBP12,').length - 1, 5);
  assert.deepEqual((await s.call('GET', '/api/watches', null, token)).watches[0].failed, ['sos_numbers']);
});

test('low battery alerts once until recharged', async (t) => {
  const s = await setup(t);
  await s.call('POST', '/api/watches', { imei: IMEI, name: 'M' }, await s.signup('a@example.com'));
  const w = await s.watch();
  for (const b of ['050', '019', '018', '022', '017', '090', '015']) w.send(`IWAP03,060009${b}00001,1,1#`);
  await until(() => s.pushed.length === 2, 'two alerts');
  assert.deepEqual(s.pushed.map((x) => x.kind), ['low_battery', 'low_battery']);
});

test('one user cannot see, control or take over the watch of another', async (t) => {
  const s = await setup(t);
  const [a, b] = [await s.signup('a@example.com'), await s.signup('b@example.com')];
  await s.call('POST', '/api/watches', { imei: IMEI, name: 'Mama' }, a);
  assert.equal((await s.call('POST', '/api/watches', { imei: IMEI, name: 'x' }, b)).status, 409);
  assert.deepEqual((await s.call('GET', '/api/watches', null, b)).watches, []);
  for (const [m, p, body] of [['POST', '/commands', { type: 'locate' }], ['PUT', '/sos-numbers', { numbers: [] }],
    ['PUT', '/mode', { mode: 'gps' }], ['PATCH', '', { name: 'x' }], ['DELETE', '', {}], ['POST', '/alerts/seen', {}]]) {
    assert.equal((await s.call(m, `/api/watches/${IMEI}${p}`, body, b)).status, 404, `${m} ${p}`);
    assert.equal((await s.call(m, `/api/watches/${IMEI}${p}`, body)).status, 401, `${m} ${p}`);
  }
});

test('unpairing and account deletion erase the data', async (t) => {
  const s = await setup(t);
  const a = await s.signup('a@example.com');
  await s.call('POST', '/api/watches', { imei: IMEI, name: 'Mama' }, a);
  const w = await s.watch();
  w.send(`IWAP10${gps()},01,en,00,#`);
  await until(() => s.pushed.length, 'sos');
  await s.call('DELETE', `/api/watches/${IMEI}`, null, a);
  const b = await s.signup('b@example.com');
  const v = (await s.call('POST', '/api/watches', { imei: IMEI, name: 'New' }, b)).watch;
  assert.deepEqual([v.alerts, v.location, v.sosNumbers, v.online], [[], null, [], true]);

  const del = (password) => s.call('POST', '/api/delete-account', { email: 'b@example.com', password });
  assert.equal((await del('wrong-password')).status, 403);
  assert.equal((await del('password1')).status, 200);
  assert.equal((await s.call('GET', '/api/me', null, b)).status, 401);
  assert.equal(s.db.get('SELECT count(*) AS n FROM users').n, 1);
  assert.equal(s.db.get('SELECT owner_id FROM watches').owner_id, null);
});

test('sign-in rules', async (t) => {
  const s = await setup(t);
  await s.signup('a@example.com');
  const login = (password) => s.call('POST', '/api/login', { email: 'A@Example.com', password });
  assert.equal((await login('password1')).status, 200);
  assert.equal((await s.call('POST', '/api/signup', { email: 'a@example.com', password: 'password1', name: 'x' })).error, 'email_taken');
  assert.equal((await s.call('POST', '/api/signup', { email: 'c@example.com', password: 'short', name: 'x' })).error, 'short_password');
  for (let i = 0; i < 9; i++) assert.equal((await login('nope')).status, 401);
  assert.equal((await login('password1')).status, 429);
});

test('a reconnect replaces the old connection and stays online', async (t) => {
  const s = await setup(t);
  const first = await s.watch();
  await first.wait(/BP00/);
  const second = await s.watch();
  await second.wait(/BP00/);
  await until(() => first.closed, 'old socket closed');
  assert.equal(s.hub.isOnline(IMEI), true);
});

test('data before login is ignored, and unlisted watches are refused', async (t) => {
  const s = await setup(t, { allowed: new Set(['111111111111111']) });
  const w = await s.watch();
  await until(() => w.closed, 'refused');
  assert.equal(s.db.get('SELECT count(*) AS n FROM watches').n, 0);
});

test('Wi-Fi lookup request, cache and fallback rejection', async () => {
  const calls = [];
  let answer = { location: { lat: 31.9, lng: 35.9 }, accuracy: 35.4 };
  const g = createGeolocator({ url: 'https://geo.test', fetch: async (u, o) => { calls.push(JSON.parse(o.body)); return Response.json(answer); } });
  const wifi = [{ mac: 'aa', dbm: -50 }, { mac: 'bb', dbm: -60 }];
  assert.deepEqual(await g({ wifi }), { lat: 31.9, lon: 35.9, accuracy: 35 });
  await g({ wifi });
  assert.equal(calls.length, 1);
  assert.equal(calls[0].considerIp, false);
  answer = { ...answer, fallback: 'ipf' };
  assert.equal(await g({ cells: [{ mcc: 416, mnc: 1, lac: 1, cid: 2 }] }), null);
});

test('push: signs in, retries, localises, and forgets uninstalled phones', async () => {
  const { privateKey } = generateKeyPairSync('rsa', { modulusLength: 2048, privateKeyEncoding: { type: 'pkcs8', format: 'pem' }, publicKeyEncoding: { type: 'spki', format: 'pem' } });
  const db = openDb(':memory:');
  db.run("INSERT INTO users VALUES (1, 'a', 'a', 'a', 1)");
  for (const [h, tok, lang] of [['1', 'phone-ar', 'ar'], ['2', 'gone', 'en']]) db.run('INSERT INTO sessions VALUES (?, 1, ?, ?, 1)', h, tok, lang);
  const sent = [];
  let failures = 1;
  const push = createPush({
    db, account: { client_email: 'x', private_key: privateKey, project_id: 'p', token_uri: 'https://oauth.test' },
    fetch: async (url, o) => {
      if (url === 'https://oauth.test') return Response.json({ access_token: 't', expires_in: 3600 });
      const { message } = JSON.parse(o.body);
      if (message.token === 'gone') return new Response('', { status: 404 });
      if (failures-- > 0) return new Response('', { status: 503 });
      sent.push(message);
      return Response.json({});
    },
  });
  await push.alert(1, { id: 1, imei: IMEI, kind: 'sos', name: 'ماما' });
  assert.equal(sent.length, 1);
  assert.equal(sent[0].android.priority, 'high');
  assert.match(sent[0].notification.body, /ماما/);
  assert.deepEqual(db.all('SELECT push_token FROM sessions ORDER BY token_hash').map((s) => s.push_token), ['phone-ar', null]);
});

test('an unknown protocol is visible in the log', async (t) => {
  const lines = [];
  const s = await setup(t, { log: (l) => lines.push(l) });
  const socket = net.connect(s.tcpPort, '127.0.0.1');
  t.after(() => socket.destroy());
  socket.write('[3G*3534567890*0002*LK]');
  await until(() => lines.some((l) => l.startsWith('RAW') && l.includes('[3G*3534567890*0002*LK]')), 'raw line');
});

test('the L16S clock being months off does not misdate its data', async (t) => {
  const s = await setup(t);
  await s.call('POST', '/api/watches', { imei: '353456789012399', name: 'M' }, await s.signup('a@example.com'));
  const w = await s.watch('353456789012399,L16S_ZX53_ZX_EN_V1.37');
  await w.wait(/^IWBP00,\d{14},3#/);
  w.send(`IWAP01261017${gps().slice(6)},#`);
  const at = await until(() => s.db.get('SELECT at FROM locations')?.at, 'location');
  assert.ok(Date.now() - at < 5000);
});

test('lookups stop at the daily limit, with some kept for an SOS', async () => {
  let clock = Date.UTC(2026, 0, 1);
  let calls = 0;
  const g = createGeolocator({ url: 'https://geo.test', dailyLimit: 10, now: () => clock,
    fetch: async () => { calls++; return Response.json({ location: { lat: 1, lng: 2 }, accuracy: 5 }); } });
  const at = (cid, o) => g({ cells: [{ mcc: 416, mnc: 77, lac: 1, cid }] }, o);
  for (let i = 1; i <= 12; i++) await at(i);
  assert.equal(calls, 8);
  assert.ok(await at(100, { urgent: true }) && await at(101, { urgent: true }));
  assert.equal(await at(102, { urgent: true }), null);
  clock += 86_400_000;
  assert.ok(await at(103));
});

// 60 frames of the 12.2 kbit/s kind, with every byte value in them, '#' included.
const FRAMES = Buffer.concat(Array.from({ length: 60 }, (_, i) => Buffer.from([0x3c, ...Array.from({ length: 31 }, (_, k) => (i * 31 + k) % 256)])));
const AMR = Buffer.concat([Buffer.from('#!AMR\n'), FRAMES]);
const packetsOf = (audio, stamp) => {
  const total = Math.ceil(audio.length / 1024);
  return Array.from({ length: total }, (_, i) => {
    const d = audio.subarray(i * 1024, (i + 1) * 1024);
    return `IWAP07,${stamp},${total},${i + 1},${d.length},${d.toString('latin1')}#`;
  });
};

test('a voice message arrives whole, once, and only its owner can play it', async (t) => {
  const s = await setup(t);
  const [a, b] = [await s.signup('a@example.com'), await s.signup('b@example.com')];
  await s.call('POST', '/api/watches', { imei: IMEI, name: 'Mama' }, a);
  const view = async () => (await s.call('GET', '/api/watches', null, a)).watches[0];
  const w = await s.watch();
  const stamp = '20261228201500';
  const [one, two] = packetsOf(AMR, stamp);
  assert.ok(one.slice(40).includes('#') && two);
  w.send(one);
  await w.wait(new RegExp(`IWBP07,${stamp},2,1,1#`));
  assert.deepEqual((await view()).voice, []);
  w.send(one); // resent, as if our answer was lost
  w.send(two);
  await w.wait(new RegExp(`IWBP07,${stamp},2,2,1#`));
  w.send(two);
  w.send('IWAP49,71#');
  await w.wait(/IWBP49#/);
  const { voice } = await view();
  assert.deepEqual([voice.length, voice[0].seconds, voice[0].heardAt], [1, 1.2, null]);
  assert.deepEqual(s.pushed.map((x) => x.kind), ['voice']);

  const url = `/api/watches/${IMEI}/voice/${voice[0].id}`;
  assert.ok(AMR.equals(await s.call('GET', url, null, a)));
  assert.equal((await s.call('GET', url, null, b)).status, 404);
  assert.equal((await s.call('GET', url)).status, 401);
  await s.call('POST', `${url}/heard`, {}, a);
  assert.ok((await view()).voice[0].heardAt);
});

test('voice packets with a wrong length, and sound without a header, still work', async (t) => {
  const s = await setup(t);
  const a = await s.signup('a@example.com');
  await s.call('POST', '/api/watches', { imei: IMEI, name: 'Mama' }, a);
  const w = await s.watch();
  const data = FRAMES.subarray(0, 320).toString('latin1');
  w.send(`IWAP07,20261228201500,1,1,300,${data}#`);
  await w.wait(/IWBP07,20261228201500,1,1,1#/);
  w.send('IWAP49,71#');
  await w.wait(/IWBP49#/);
  assert.equal((await s.call('GET', '/api/watches', null, a)).watches[0].voice[0].seconds, 0.2);
  assert.equal(toAmrFile(Buffer.from('this is not sound')).seconds, null);
});

test('Locate now turns GPS on for a few minutes, then restores the mode', async (t) => {
  const s = await setup(t);
  const a = await s.signup('a@example.com');
  await s.call('POST', '/api/watches', { imei: IMEI, name: 'Mama' }, a);
  const url = `/api/watches/${IMEI}`;
  const w = await s.watch();
  await s.call('PUT', `${url}/mode`, { mode: 'saving' }, a);
  await s.call('POST', `${url}/commands`, { type: 'locate' }, a);
  await w.wait(/IWBP33,\d+,\d+,2#[^]*IWBP33,\d+,\d+,3#[^]*IWBP16,/);
  w.got = '';
  w.send(`IWAP01${gps('V')},#`);
  await w.wait(/IWBP01#/);
  assert.equal((await s.call('GET', '/api/watches', null, a)).watches[0].report.gps, false);
  s.clock.offset += 7 * 60_000;
  w.send(`IWAP01${gps()},#`);
  await w.wait(/IWBP33,\d+,\d+,2#/);
  const v = (await s.call('GET', '/api/watches', null, a)).watches[0];
  assert.deepEqual([v.report.gps, v.mode], [true, 'saving']);

  // In a mode that already uses GPS there is nothing to switch.
  await s.call('PUT', `${url}/mode`, { mode: 'gps' }, a);
  w.got = '';
  await s.call('POST', `${url}/commands`, { type: 'locate' }, a);
  await w.wait(/IWBP16,/);
  assert.ok(!w.got.includes('BP33'));
});

test('a database from the first release is upgraded with its data', (t) => {
  const path = `/tmp/awnak-upgrade-${process.pid}.db`;
  t.after(() => rmSync(path, { force: true }));
  const old = new DatabaseSync(path);
  old.exec("CREATE TABLE watches (imei TEXT PRIMARY KEY, owner_id INTEGER, name TEXT, last_seen INTEGER, battery INTEGER, signal INTEGER, steps INTEGER, steps_at INTEGER, low_battery_sent INTEGER NOT NULL DEFAULT 0, sos_numbers TEXT NOT NULL DEFAULT '[]', mode TEXT); INSERT INTO watches (imei, name, sos_numbers) VALUES ('1', 'Mama', '[\"1\",\"2\",\"3\"]')");
  old.close();
  for (let i = 0; i < 2; i++) {
    const db = openDb(path);
    const w = db.get('SELECT * FROM watches');
    assert.deepEqual([w.name, w.gps_boost_until, w.sos_numbers, w.final_number, w.last_call], ['Mama', null, '["1","2"]', '3', 'number']);
    db.close();
  }
});
