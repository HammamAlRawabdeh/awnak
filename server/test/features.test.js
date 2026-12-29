import test from 'node:test';
import assert from 'node:assert/strict';
import { estimateRest } from '../src/activity.js';
import { distance, isInside } from '../src/zones.js';
import { IMEI, gps, setup, until } from './setup.js';

const url = `/api/watches/${IMEI}`;
async function paired(t) {
  const s = await setup(t);
  const a = await s.signup('a@example.com');
  await s.call('POST', '/api/watches', { imei: IMEI, name: 'Mama' }, a);
  const view = async (token = a) => (await s.call('GET', '/api/watches', null, token)).watches[0];
  return { ...s, s, a, view };
}

test('the last call is the final number by default, and 911 only when chosen after family', async (t) => {
  const { s, a, view } = await paired(t);
  const w = await s.watch();
  const put = (body) => s.call('PUT', `${url}/sos-numbers`, body, a);
  await put({ numbers: ['0790000001', '0790000002'], finalNumber: '0790000003' });
  await w.wait(/IWBP12,\d+,\d+,0790000001,0790000002,0790000003#/);
  assert.equal((await view()).lastCall, 'number');

  await put({ numbers: ['0790000001', ''], finalNumber: '0790000003', lastCall: '911' });
  await w.wait(/IWBP12,\d+,\d+,0790000001,911,#/);
  assert.deepEqual([(await view()).lastCall, (await view()).finalNumber], ['911', '0790000003']);

  assert.equal((await put({ numbers: ['', ''], lastCall: '911' })).error, 'family_first');
  for (const n of ['911', '112', '+962911']) assert.equal((await put({ numbers: [n] })).error, 'emergency_number');
  assert.equal((await put({ numbers: ['0790000001'], finalNumber: '911' })).error, 'emergency_number');

  // The 1.1 app sends three plain numbers.
  await put({ numbers: ['0790000001', '0790000002', '0790000004'], lastCall: 'number' });
  await w.wait(/IWBP12,\d+,\d+,0790000001,0790000002,0790000004#/);
});

test('leaving a safe zone alerts once; imprecise positions do not', async (t) => {
  const { s, a, view, pushed } = await paired(t);
  const w = await s.watch();
  const at = async (lat, lon) => {
    w.got = '';
    w.send(`IWAP01${gps('A', '080', lat, lon)},#`);
    await until(async () => { const p = (await view()).location; return p && Math.abs(p.lat - lat) < 1e-4 && Math.abs(p.lon - lon) < 1e-4; }, 'moved');
  };
  await at(31.95, 35.91);
  assert.equal((await s.call('POST', `${url}/zones`, { name: 'Home', lat: 31.95, lon: 35.91, radius: 50 }, a)).error, 'bad_zone');
  await s.call('POST', `${url}/zones`, { name: 'Home', lat: 31.95, lon: 35.91, radius: 200 }, a);
  assert.equal((await view()).zones[0].inside, true);
  assert.equal(pushed.length, 0);
  await at(31.9515, 35.91); // 167 m away, still inside
  await at(31.9555, 35.91); // 612 m
  await at(31.9565, 35.91);
  await at(31.95, 35.91);
  assert.deepEqual(pushed.map((x) => [x.kind, x.detail]), [['zone_exit', 'Home'], ['zone_enter', 'Home']]);
  await s.call('DELETE', `${url}/zones/${(await view()).zones[0].id}`, null, a);
  assert.deepEqual((await view()).zones, []);

  const home = { lat: 31.95, lon: 35.91, radius: 200 };
  const away = { lat: 31.96, lon: 35.91 }; // 1.1 km
  assert.ok(Math.abs(distance(home, away) - 1112) < 5);
  assert.equal(isInside(home, { ...away, source: 'network', accuracy: 40 }), false);
  assert.equal(isInside(home, { ...away, source: 'network', accuracy: 1500 }), null);
  assert.equal(isInside(home, { ...home, source: 'network', accuracy: 1500 }), null);
});

test('reminders, contacts and the watch number are checked, saved and sent', async (t) => {
  const { s, a, view } = await paired(t);
  const w = await s.watch();
  const pill = { time: '08:30', days: [5, 1], kind: 'medicine', label: 'Blood pressure pill' };
  await s.call('PUT', `${url}/reminders`, { reminders: [pill] }, a);
  await w.wait(/IWBP85,\d+,\d+,1,1,0830,15,1,1#/);
  assert.deepEqual((await view()).reminders[0], { ...pill, days: [1, 5], on: true, clip: null });
  for (const bad of [{ time: '25:00' }, { days: [] }, { days: [8] }, { kind: 'x' }]) {
    assert.equal((await s.call('PUT', `${url}/reminders`, { reminders: [{ ...pill, ...bad }] }, a)).error, 'bad_reminder');
  }
  await s.call('PUT', `${url}/contacts`, { contacts: [{ name: 'سارة', number: '079 000 0001' }], contactsOnly: true }, a);
  await w.wait(/IWBP84,\d+,\d+,1#[^]*IWBP14,\d+,\d+,3306270631062906\|0790000001,,,,,,,,,#/);
  assert.equal((await s.call('PUT', `${url}/contacts`, { contacts: [{ name: '', number: '079' }] }, a)).error, 'bad_contact');
  await s.call('PUT', `${url}/phone`, { phone: '0770000000' }, a);
  assert.deepEqual([(await view()).phone, (await view()).contactsOnly], ['0770000000', true]);
});

test('an invited caregiver sees and is alerted, within the permission given', async (t) => {
  const { s, a, view, pushed } = await paired(t);
  const [b, c] = [await s.signup('b@example.com'), await s.signup('c@example.com')];
  const { code } = await s.call('POST', `${url}/invites`, { role: 'view' }, a);
  assert.equal((await s.call('POST', '/api/join', { code: 'AAAAAAAA' }, b)).error, 'bad_code');
  assert.equal((await s.call('POST', '/api/join', { code: `${code.slice(0, 4)}-${code.slice(4).toLowerCase()}` }, b)).watch.role, 'view');
  assert.equal((await s.call('POST', '/api/join', { code }, c)).error, 'bad_code', 'a code works once');

  const w = await s.watch();
  w.send(`IWAP10${gps()},05,en,00,#`);
  await until(() => pushed.length === 2, 'both are alerted');
  await s.call('POST', `${url}/alerts/seen`, {}, b);
  assert.equal((await view()).alerts[0].seenBy, 'Test');
  assert.equal((await view(b)).caregivers[0].email, null);

  const mode = () => s.call('PUT', `${url}/mode`, { mode: 'gps' }, b);
  assert.deepEqual([(await mode()).status, (await mode()).error], [403, 'view_only']);
  const id = (await view()).caregivers.find((x) => x.role === 'view').id;
  await s.call('PATCH', `${url}/caregivers/${id}`, { role: 'full' }, a);
  assert.equal((await mode()).status, 200);
  assert.equal((await s.call('POST', `${url}/invites`, { role: 'full' }, b)).status, 403);
  assert.equal((await s.call('DELETE', `${url}/caregivers/${id}`, null, b)).status, 403);

  await s.call('DELETE', url, null, b); // leaves, the watch stays
  assert.equal(await view(b), undefined);
  assert.equal((await view()).name, 'Mama');
  assert.equal((await s.call('GET', `${url}/activity`, null, b)).status, 404);
});

test('an SOS nobody has seen is pushed again, at most twice', async (t) => {
  const { s, a, pushed, hub, clock } = await paired(t);
  const w = await s.watch();
  w.send(`IWAP10${gps()},01,en,00,#`);
  await until(() => pushed.length === 1, 'sos');
  hub.remind();
  assert.equal(pushed.length, 1);
  clock.offset = 3 * 60_000; hub.remind(); hub.remind();
  assert.equal(pushed.length, 2);
  clock.offset = 6 * 60_000; hub.remind(); hub.remind();
  assert.equal(pushed.length, 3);
  w.got = '';
  w.send(`IWAP10${gps()},05,en,00,#`);
  await until(() => pushed.length === 4, 'fall');
  await s.call('POST', `${url}/alerts/seen`, {}, a);
  clock.offset = 12 * 60_000; hub.remind();
  assert.equal(pushed.length, 4);
});

test('daily steps, and rest estimated from a night without steps', async (t) => {
  const { s, a } = await paired(t);
  const w = await s.watch();
  w.send('IWAPHT,60,120,80#IWAPHT,82,120,80#IWAP03,06000908000102,120,30#IWAP03,06000908000102,450,30#');
  const today = async () => (await s.call('GET', `${url}/activity`, null, a)).days[0];
  await until(async () => (await today()).steps === 450, 'steps');
  assert.equal((await today()).rest, null);
  assert.deepEqual([(await today()).heartRate, (await today()).spo2], [{ min: 60, max: 82 }, null]);

  const MIN = 60_000;
  /** Reports every 8 minutes; `walks` are [from, to] in minutes. */
  const night = (walks, { battery = () => 60, minutes = 12 * 60, skip = () => false } = {}) => {
    let steps = 0;
    const out = [];
    for (let m = 0; m <= minutes; m += 8) {
      if (walks.some(([x, y]) => m > x && m <= y)) steps += 80;
      if (!skip(m)) out.push({ at: m * MIN, steps, battery: battery(m) });
    }
    return estimateRest(out);
  };
  const evening = [0, 120];
  const morning = [600, 720];
  const quiet = night([evening, morning]);
  assert.ok(Math.abs(quiet.minutes - 480) <= 8 && quiet.breaks === 0);
  const bathroom = night([evening, [300, 316], morning]);
  assert.ok(bathroom.breaks === 1 && bathroom.minutes > 440 && bathroom.minutes < 480);
  assert.equal(night([evening, [300, 420], morning]).breaks, 0, 'two hours up ends the night');
  assert.equal(night([evening, [250, 420], [500, 720]]), null, 'too short');
  assert.equal(night([evening, morning], { battery: (m) => Math.min(100, 20 + m / 5) }), null, 'on the charger');
  assert.equal(night([evening, morning], { skip: (m) => m > 200 && m < 500 }), null, 'no reports');
});

test('fall detection: both settings are sent, and the watch confirms each', async (t) => {
  const { call, signup, watch } = await setup(t);
  const a = await signup('a@example.com');
  await call('POST', '/api/watches', { imei: IMEI, name: 'Mama' }, a);
  const w = await watch();
  await w.wait(/IWBP00/);
  const url = `/api/watches/${IMEI}`;
  const view = async () => (await call('GET', '/api/watches', null, a)).watches[0];
  assert.equal((await view()).fallLevel, null);
  assert.equal((await call('PUT', `${url}/fall`, { level: 'extreme' }, a)).status, 400);
  await call('PUT', `${url}/fall`, { level: 'high' }, a);
  const [, on] = await w.wait(new RegExp(`IWBP76,${IMEI},(\\d{6}),1#`));
  const [, level] = await w.wait(new RegExp(`IWBP77,${IMEI},(\\d{6}),3#`));
  assert.deepEqual((await view()).pending.sort(), ['fall_level', 'fall_switch']);
  w.send(`IWAP76,${on}#IWAP77,${level}#`);
  await until(async () => (await view()).pending.length === 0, 'confirmed');
  assert.equal((await view()).fallLevel, 'high');
  w.got = '';
  await call('PUT', `${url}/fall`, { level: 'off' }, a);
  await w.wait(/IWBP76,\d+,\d{6},0#/);
  assert.ok(!w.got.includes('BP77'));
});
