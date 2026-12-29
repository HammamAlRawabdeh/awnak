import test from 'node:test';
import assert from 'node:assert/strict';
import { rate } from '../src/health.js';
import { speech } from '../src/speech.js';
import { toAmrFile } from '../src/amr.js';
import { IMEI, setup, until } from './setup.js';

const url = `/api/watches/${IMEI}`;
const MIN = 60_000;

async function paired(t) {
  const s = await setup(t);
  const a = await s.signup('a@example.com');
  await s.call('POST', '/api/watches', { imei: IMEI, name: 'Mama' }, a);
  const w = await s.watch();
  await w.wait(/IWBP00/);
  const view = async () => (await s.call('GET', '/api/watches', null, a)).watches[0];
  /** Sends a health message and waits until the server has handled it. */
  const read = async (m) => {
    const n = w.got.split('IWBPHP#').length;
    w.send(m);
    await until(() => w.got.split('IWBPHP#').length > n, 'reply');
    await until(async () => true, 'settled');
  };
  return { ...s, a, w, view, read };
}

test('ratings follow NEWS2 and the AHA categories at their edges', () => {
  const level = (...a) => { const r = rate(...a); return r.direction ? `${r.level} ${r.direction}` : r.level; };
  assert.deepEqual([40, 41, 50, 51, 90, 91, 110, 111, 130, 131].map((v) => level('heart_rate', v)),
    ['critical low', 'slight low', 'slight low', 'normal', 'normal', 'slight high', 'slight high', 'marked high', 'marked high', 'critical high']);
  assert.deepEqual([91, 92, 93, 94, 95, 96, 100].map((v) => level('spo2', v)),
    ['critical low', 'marked low', 'marked low', 'slight low', 'slight low', 'normal', 'normal']);
  assert.deepEqual([[90, 60], [100, 60], [101, 60], [119, 79], [120, 79], [115, 80], [139, 89], [140, 70], [130, 90], [180, 120], [181, 80], [150, 121], [95, 92]]
    .map((v) => level('blood_pressure', ...v)),
  ['critical low', 'marked low', 'normal', 'normal', 'slight high', 'slight high', 'slight high', 'marked high', 'marked high', 'marked high', 'critical high', 'critical high', 'marked high']);
});

test('a very dangerous reading is measured again before the family is alerted', async (t) => {
  const { w, view, read, hub, clock, pushed } = await paired(t);
  hub.tick();
  await read('IWAPHP,72,120,80,86,,,,,,,,,#');
  assert.equal((await view()).health.spo2.level, 'critical');
  await read('IWAPHP,72,120,80,85,,,,,,,,,#'); // the same measurement, still settling
  assert.equal(pushed.length, 0);
  clock.offset = 61_000; hub.tick();
  await w.wait(/IWBPXZ,/);
  clock.offset = 70_000;
  await read('IWAPHP,72,120,80,87,,,,,,,,,#');
  assert.deepEqual(pushed.map((x) => [x.kind, x.detail]), [['health', 'spo2|87|confirmed']]);

  // Not again for the same thing within half an hour.
  clock.offset = 5 * MIN; await read('IWAPHP,,,,86,,,,,,,,,#');
  clock.offset = 7 * MIN; await read('IWAPHP,,,,86,,,,,,,,,#');
  assert.equal((await view()).alerts.length, 1);
  assert.ok(!w.got.includes('BP12'), 'a reading never touches the numbers the watch calls');
});

test('a wrong first reading alerts nobody, a missing second one does', async (t) => {
  const { read, hub, clock, pushed } = await paired(t);
  await read('IWAPHP,150,,,,,,,,,,,,#');
  clock.offset = 70_000;
  await read('IWAPHP,82,,,,,,,,,,,,#');
  clock.offset = 10 * MIN; hub.tick();
  assert.equal(pushed.length, 0);

  await read('IWAPHP,,195,125,,,,,,,,,,#');
  clock.offset = 17 * MIN; hub.tick();
  assert.deepEqual(pushed.map((x) => x.detail), ['blood_pressure|195/125|single']);
});

test('a reminder is spoken on the watch a minute before its alarm, packet by packet', async (t) => {
  for (const kind of ['medicine', 'water', 'move']) for (const l of ['ar', 'en']) assert.ok(toAmrFile(speech(kind, l)).seconds > 1);
  const { call, a, w, hub, clock, view } = await paired(t);
  const start = Math.ceil(Date.now() / MIN) * MIN + 5 * MIN;
  const local = new Date(start + 3 * 60 * MIN);
  const reminder = { time: local.toISOString().slice(11, 16), days: [local.getUTCDay() || 7], kind: 'water' };
  await call('PUT', `${url}/reminders`, { reminders: [reminder] }, a);
  assert.equal((await view()).remindersSpoken, true);
  const at = (ms) => { clock.offset = ms - Date.now(); hub.tick(); };
  at(start - 90_000);
  assert.ok(!w.got.includes('BP28'));
  at(start - 59_000); at(start - 54_000);
  const clip = speech('water', 'en').toString('latin1');
  const total = Math.ceil(clip.length / 1024);
  for (let i = 1; i <= total; i++) {
    const head = `IWBP28,410077006E0061006B00,0000,${total},${i},`;
    await until(() => w.got.includes(head), `packet ${i}`);
    assert.equal(w.got.split(head).length, 2, 'sent once');
    if (i === 1) { // refused once, so it is sent again
      w.send(`IWAP28,410077006E0061006B00,0000,${total},1,0#`);
      await until(() => w.got.split(head).length === 3, 'resent');
    }
    w.send(`IWAP28,410077006E0061006B00,0000,${total},${i},1#`);
  }
  const sent = [...w.got.matchAll(/IWBP28,\w+,0000,\d+,(\d+),(\d+),/g)].slice(1)
    .map((m) => w.got.slice(m.index + m[0].length, m.index + m[0].length + Number(m[2]))).join('');
  assert.equal(sent, clip);

  await call('PUT', `${url}/reminders`, { reminders: [reminder], spoken: false }, a);
  w.got = '';
  at(start - 90_000 + 7 * 24 * 60 * MIN);
  at(start - 59_000 + 7 * 24 * 60 * MIN);
  await new Promise((r) => setTimeout(r, 50));
  assert.ok(!w.got.includes('BP28'));
});

test('automatic measurements take turns', async (t) => {
  const { call, a, w, hub, clock } = await paired(t);
  assert.equal((await call('PUT', `${url}/measure-every`, { minutes: 5 }, a)).error, 'bad_interval');
  await call('PUT', `${url}/measure-every`, { minutes: 60 }, a);
  const hour = Math.ceil(Date.now() / (60 * MIN)) * 60 * MIN;
  for (let m = -1; m < 30; m++) { clock.offset = hour + m * MIN - Date.now(); hub.tick(); }
  await w.wait(/BPXZ/);
  const kinds = [...w.got.matchAll(/IW(BPX.)/g)].map((m) => m[1]);
  assert.deepEqual([...new Set(kinds)], ['BPXL', 'BPXY', 'BPXZ']);
});

test('a reminder can use the caregiver\'s own recording', async (t) => {
  const { call, a, w, hub, clock, view, db } = await paired(t);
  const own = speech('move', 'ar');
  const other = speech('water', 'ar');
  const add = async (audio) => call('POST', `${url}/clips`, { audio: audio.toString('base64') }, a);
  assert.equal((await add(Buffer.from('not a recording at all'))).status, 400);
  assert.equal((await add(Buffer.concat([own, ...Array(2).fill(own.subarray(6))]))).status, 400, 'too long');
  const first = (await add(own.subarray(6))).id; // the header may be missing
  const second = (await add(other)).id;
  assert.deepEqual(await call('GET', `${url}/clips/${first}`, null, a), own);

  // Another watch cannot use it.
  const b = await call('POST', '/api/signup', { email: 'b@example.com', password: 'password1', name: 'B' });
  assert.equal((await call('GET', `${url}/clips/${first}`, null, b.token)).status, 404);

  /** Plays the watch: takes every packet of one message and returns its sound. */
  const listen = async (audio) => {
    const total = Math.ceil(audio.length / 1024);
    for (let i = 1; i <= total; i++) {
      await until(() => w.got.includes(`,${total},${i},`) && w.got.endsWith('#'), `packet ${i}`);
      w.send(`IWAP28,410077006E0061006B00,0000,${total},${i},1#`);
    }
    await until(async () => { await new Promise((r) => setTimeout(r, 20)); return true; }, 'handled');
    const sound = [...w.got.matchAll(/IWBP28,\w+,0000,\d+,(\d+),(\d+),/g)]
      .map((m) => w.got.slice(m.index + m[0].length, m.index + m[0].length + Number(m[2]))).join('');
    w.got = '';
    return Buffer.from(sound, 'latin1');
  };
  w.got = '';
  assert.equal((await call('POST', `${url}/speak`, { kind: 'move', clip: first }, a)).sent, true);
  assert.deepEqual(await listen(own), own);

  // Two reminders at the same time are both spoken, one after the other.
  const start = Math.ceil(Date.now() / MIN) * MIN + 5 * MIN;
  const local = new Date(start + 3 * 60 * MIN);
  const reminder = { time: local.toISOString().slice(11, 16), days: [local.getUTCDay() || 7], kind: 'medicine' };
  await call('PUT', `${url}/reminders`, { reminders: [{ ...reminder, clip: first }, { ...reminder, clip: second }, { ...reminder, clip: 999, on: false }] }, a);
  assert.deepEqual((await view()).reminders.map((r) => r.clip), [first, second, null]);
  const at = (ms) => { clock.offset = ms - Date.now(); hub.tick(); };
  at(start - 90_000);
  await until(() => w.got.includes('BP85'), 'reminders sent');
  w.got = '';
  at(start - 59_000);
  assert.deepEqual(await listen(own), own);
  at(start - 58_000);
  assert.ok(!w.got.includes('BP28'), 'waits until the first one has played');
  at(start - 45_000);
  assert.deepEqual(await listen(other), other);

  // Recordings that no reminder uses are removed after an hour.
  db.run('UPDATE clips SET at = at - ?', 2 * 60 * MIN);
  await call('PUT', `${url}/reminders`, { reminders: [{ ...reminder, clip: second }] }, a);
  assert.equal((await call('GET', `${url}/clips/${first}`, null, a)).status, 404);
  assert.deepEqual(await call('GET', `${url}/clips/${second}`, null, a), other);
});
