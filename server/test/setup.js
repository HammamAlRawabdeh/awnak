// Runs the real TCP and HTTP servers so tests can play both the watch and the app.
import assert from 'node:assert/strict';
import net from 'node:net';
import { openDb } from '../src/db.js';
import { createHub } from '../src/hub.js';
import { createWatchServer } from '../src/watch-server.js';
import { createApi } from '../src/api.js';

export const IMEI = '353456789012345';
const listen = (s) => new Promise((r) => s.listen(0, '127.0.0.1', () => r(s.address().port)));
export const until = async (fn, what) => {
  for (let i = 0; i < 200; i++) {
    const v = await fn();
    if (v) return v;
    await new Promise((r) => setTimeout(r, 10));
  }
  assert.fail(`timed out: ${what}`);
};

export async function setup(t, { geolocate = async () => null, allowed = null, log } = {}) {
  const clock = { offset: 0 };
  const now = () => Date.now() + clock.offset;
  const pushed = [];
  const push = { enabled: true, alert: async (user, a) => { pushed.push({ user, ...a }); } };
  const db = openDb(':memory:');
  const hub = createHub({ db, push, geolocate, now });
  const tcp = createWatchServer({ hub, allowed, log });
  const api = createApi({ db, hub, push });
  const [tcpPort, apiPort] = await Promise.all([listen(tcp), listen(api)]);
  const watches = [];
  t.after(() => { watches.forEach((w) => w.socket.destroy()); tcp.close(); api.close(); api.closeAllConnections(); });

  const call = async (method, path, body, token) => {
    const res = await fetch(`http://127.0.0.1:${apiPort}${path}`, {
      method, headers: token ? { authorization: `Bearer ${token}` } : {}, body: body && JSON.stringify(body),
    });
    if (res.headers.get('content-type') === 'audio/amr') return Buffer.from(await res.arrayBuffer());
    return { status: res.status, ...(await res.json()) };
  };
  const signup = async (email) => (await call('POST', '/api/signup', { email, password: 'password1', name: 'Test' })).token;
  const watch = async (imei = IMEI) => {
    const socket = net.connect(tcpPort, '127.0.0.1');
    const w = { socket, got: '', closed: false, send: (m) => socket.write(m, 'latin1') };
    socket.setEncoding('latin1');
    socket.on('data', (d) => { w.got += d; });
    socket.on('close', () => { w.closed = true; });
    socket.on('error', () => {});
    w.wait = async (re) => (await until(() => re.exec(w.got) || null, `${re} in ${w.got}`));
    watches.push(w);
    w.send(`IWAP00${imei}#`);
    return w;
  };
  return { tcpPort, db, hub, call, signup, watch, pushed, clock };
}

export const gps = (state = 'A', battery = '080', lat = 31.9539, lon = 35.9106) => {
  const s = new Date().toISOString().replace(/\D/g, '');
  const dm = (v, w) => `${String(Math.floor(v)).padStart(w, '0')}${((v % 1) * 60).toFixed(4).padStart(7, '0')}`;
  const pos = state === 'A' ? `${dm(lat, 2)}N${dm(lon, 3)}E` : '0000.0000N00000.0000E';
  return `${s.slice(2, 8)}${state}${pos}000.0${s.slice(8, 14)}000.00060009${battery}00001,416,1,9520,3671`;
};
