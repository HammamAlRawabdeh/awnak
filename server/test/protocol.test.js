import test from 'node:test';
import assert from 'node:assert/strict';
import { Framer, encodeCommand, parse, replyTo } from '../src/protocol.js';

// Messages marked "doc" are the examples printed in the supplier's protocol document.
const p = (s) => parse(s.replace(/#$/, ''));
const WIFI = 'Home|74-DE-2B-44-88-8C|97& Home1|74-DE-2B-44-88-8C|97';

test('login (doc)', () => {
  const m = p('IWAP00353456789012345#');
  assert.equal(m.imei, '353456789012345');
  assert.equal(replyTo(m, { now: Date.UTC(2015, 0, 1, 12, 52, 23), timezone: 8 }), 'IWBP00,20150101125223,8#');
});

test('location (doc)', () => {
  const m = p(`IWAP01080524A2232.9806N11404.9355E000.1061830323.8706000908000102,460,0,9520,3671,${WIFI}#`);
  assert.deepEqual(m.gps, { lat: 22.549677, lon: 114.082258, speed: 0.1 });
  assert.equal(m.time, Date.UTC(2008, 4, 24, 6, 18, 30));
  assert.deepEqual(m.status, { signal: 60, satellites: 9, battery: 80, mode: 2 });
  assert.deepEqual(m.cells, [{ mcc: 460, mnc: 0, lac: 9520, cid: 3671 }]);
  assert.deepEqual(m.wifi[0], { mac: '74:de:2b:44:88:8c', dbm: -53 });
  assert.equal(m.wifi.length, 2);
  assert.equal(replyTo(m), 'IWBP01#');
});

test('location without a GPS fix, and in the south-west', () => {
  assert.equal(p('IWAP01261227V0000.0000N00000.0000E000.0061830000.0006000008000001,416,1,9520,3671,#').gps, null);
  const m = p('IWAP01261227A2232.9806S04304.9355W000.1061830323.8706000908000102,724,0,1,2,#');
  assert.ok(m.gps.lat < 0 && m.gps.lon < 0);
});

test('several cell towers (doc)', () => {
  const m = p('IWAP02,zh_cn,0,7,460,0,9520|3671|13,9520|3672|12,9520|3673|11,9520|3674|10,9520|3675|9,9520|3676|8,9520|3677|7,4,1|D8-24-BD-79-FA-1F|59&2|3C-46-D8-6D-CE-01|81&3|0C-4C-39-1A-7C-65|69&4|70-A8-E3-5D-D7-C0|65#');
  assert.equal(m.cells.length, 7);
  assert.equal(m.wifi.length, 4);
  assert.equal(replyTo(m), 'IWBP02#');
});

test('heartbeat (doc)', () => {
  const m = p('IWAP03,06000908000102,5555,30#');
  assert.equal(m.status.battery, 80);
  assert.equal(m.steps, 5555);
  assert.equal(replyTo(m), 'IWBP03#');
});

test('alarms (doc, with each alarm code)', () => {
  const alarm = (code) => p(`IWAP10080524A2232.9806N11404.9355E000.1061830323.8706000908000502,460,0,9520,3671,${code},zh-cn,00,${WIFI}#`);
  assert.deepEqual(['00', '01', '03', '05', '06', '09'].map((c) => alarm(c).alarm), [null, 'sos', 'not_worn', 'fall', 'fall', 'other']);
  assert.equal(alarm('01').wifi.length, 2);
  assert.equal(replyTo(alarm('01')), 'IWBP10#');
});

test('health (doc), with blanks', () => {
  assert.equal(p('IWAP49,68#').heartRate, 68);
  assert.equal(replyTo(p('IWAP49,68#')), 'IWBP49#');
  const ht = p('IWAPHT,60,130,85#');
  assert.deepEqual([ht.heartRate, ht.systolic, ht.diastolic], [60, 130, 85]);
  assert.equal(replyTo(ht), 'IWBPHT#');
  const hp = p('IWAPHP,60,130,85,95,90,,,,,,,,#');
  assert.equal(hp.spo2, 95);
  assert.equal(replyTo(hp), 'IWBPHP#');
  const blank = p('IWAPHP,,,,97,,,,,,,,,#');
  assert.deepEqual([blank.heartRate, blank.spo2], [null, 97]);
});

test('never answers acks or unknown codes, because IWBP17# is a factory reset', () => {
  for (const s of ['IWAP17,080835#', 'IWAP31,080835#', 'IWAP12,080835,1,2,3#', 'IWAP99,1#', 'IWZZ#']) assert.equal(replyTo(p(s)), null);
});

test('malformed messages are acknowledged but not used', () => {
  const m = p('IWAP01garbage#');
  assert.equal(m.type, 'invalid');
  assert.equal(replyTo(m), 'IWBP01#');
});

test('commands match the document', () => {
  const c = (t, params) => encodeCommand(t, params, '353456789012345', '080835');
  assert.equal(c('locate'), 'IWBP16,353456789012345,080835#');
  assert.equal(c('sos_numbers', { numbers: ['0791234567', '+962791234567'] }), 'IWBP12,353456789012345,080835,0791234567,+962791234567,#');
  assert.equal(c('mode', { mode: 'emergency' }), 'IWBP33,353456789012345,080835,3#');
  assert.equal(c('mode', { mode: 'gps' }), 'IWBP34,353456789012345,080835,8,300,1#');
  assert.equal(c('heart_rate'), 'IWBPXL,353456789012345,080835#');
});

test('framing: split anywhere, joined, junk, and # inside binary data', () => {
  const stream = 'junkIWAP00353456789012345#\r\nIWAP07,20140818064408,6,1,8,ab#IWc#d#IWAP49,68#';
  const want = ['IWAP00353456789012345', 'IWAP07,20140818064408,6,1,8,ab#IWc#d', 'IWAP49,68'];
  assert.deepEqual(new Framer().push(stream), want);
  const f = new Framer();
  assert.deepEqual([...stream].flatMap((c) => f.push(c)), want);
  assert.equal(replyTo(parse(want[1])), 'IWBP07,20140818064408,6,1,1#');
});

test('a Wi-Fi name containing # does not hide the next message', () => {
  const got = new Framer().push('IWAP01x,a#b|74-DE-2B-44-88-8C|97#IWAP49,68#');
  assert.equal(got.at(-1), 'IWAP49,68');
});

test('login from the real L16S watch, with its firmware appended', () => {
  const m = p('IWAP00353456789012399,L16S_ZX53_ZX_EN_V1.37#');
  assert.equal(m.imei, '353456789012399');
  assert.match(replyTo(m), /^IWBP00,\d{14},3#$/);
  assert.equal(p('IWAP00,L16S#').type, 'invalid');
});

test('extra fields and unreadable positions do not lose data or an SOS', () => {
  assert.equal(p('IWAP03,06000908000102,5555,30,extra,1#').steps, 5555);
  assert.equal(p('IWAP03,060009080,12,30#').status.battery, 80);
  assert.equal(p('IWAP49,68,extra#').heartRate, 68);
  const sos = p('IWAP10261228Xodd,416,77,1,2,01,en,00,#');
  assert.deepEqual([sos.type, sos.alarm, sos.gps, sos.cells.length], ['alarm', 'sos', null, 1]);
  assert.equal(p('IWAP10odd#').alarm, 'other');
  assert.equal(replyTo(p('IWAP10odd#')), 'IWBP10#');
  assert.equal(p('IWAP01261228Xodd,416,77,1,2,#').cells.length, 1);
});

test('messages captured from the real L16S watch (addresses changed)', () => {
  const hb = p('IWAP03,10000006100001,00000,00#');
  assert.deepEqual([hb.status, hb.steps], [{ signal: 100, satellites: 0, battery: 61, mode: 1 }, 0]);
  const net = p('IWAP02,zh_cn,0,1,416,77,54122|1075|31,4,a|02-00-00-00-00-01|85&a|02-00-00-00-00-02|67&a|02-00-00-00-00-03|66&a|02-00-00-00-00-04|66#');
  assert.deepEqual(net.cells, [{ mcc: 416, mnc: 77, lac: 54122, cid: 1075, dbm: -119 }]);
  assert.deepEqual(net.wifi.map((w) => w.dbm), [-65, -83, -84, -84]);
  const pos = '261228V0000.0000N00000.0000E000.1200521323.8710000006300011,416,77,54122,1075';
  const sos = p(`IWAP10${pos},01,zh-cn,00,a|02-00-00-00-00-01|87&a|02-00-00-00-00-02|71#`);
  assert.deepEqual([sos.alarm, sos.gps, sos.status.battery, sos.time, sos.wifi.length, sos.cells.length],
    ['sos', null, 63, Date.UTC(2026, 11, 28, 20, 5, 21), 2, 1]);
  const loc = p(`IWAP01${pos},a|02-00-00-00-00-01|90&a|02-00-00-00-00-02|79&a|02-00-00-00-00-03|73#`);
  assert.deepEqual([loc.type, loc.wifi.length, replyTo(loc)], ['location', 3, 'IWBP01#']);
  assert.equal(replyTo(p('IWAPWT#')), null);
});

test('contacts, call filter and reminders match the document', () => {
  const c = (t, params) => encodeCommand(t, params, '353456789012345', '080835');
  assert.equal(c('contacts', { contacts: [{ name: '姓名', number: '0790000001' }] }), 'IWBP14,353456789012345,080835,D3590D54|0790000001,,,,,,,,,#');
  assert.equal(c('contacts_only', { on: true }), 'IWBP84,353456789012345,080835,1#');
  assert.equal(c('reminders', { reminders: [
    { time: '09:00', days: [1, 3, 5], on: true, kind: 'medicine' },
    { time: '21:30', days: [7], on: false, kind: 'move' }] }), 'IWBP85,353456789012345,080835,1,2,0900,135,1,1@2130,7,0,3#');
  assert.equal(c('reminders', { reminders: [] }), 'IWBP85,353456789012345,080835,0,0#');
});
