import net from 'node:net';
import { Framer, parse, replyTo } from './protocol.js';

const LOGIN_TIMEOUT = 60_000;
const printable = (s) => s.slice(0, 400).replace(/[^\x20-\x7e]/g, '.');

export function createWatchServer({ hub, timezone = 3, idleMinutes = 70, allowed = null, log = () => {} }) {
  const sockets = new Map(); // imei -> current socket

  return net.createServer((socket) => {
    const from = `${socket.remoteAddress}:${socket.remotePort}`;
    const framer = new Framer();
    let imei = null;
    const send = (text) => {
      log(`>> ${imei ?? from} ${printable(text)}`);
      if (socket.writable) socket.write(text, 'latin1');
    };

    log(`CONNECT ${from}`);
    socket.setEncoding('latin1');
    socket.setKeepAlive(true, 60_000);
    socket.setTimeout(LOGIN_TIMEOUT, () => socket.destroy());

    socket.on('data', (chunk) => {
      const messages = framer.push(chunk);
      // Shows what a watch sends if its firmware does not speak our protocol.
      if (!imei && !messages.length) log(`RAW ${from} ${printable(chunk)}`);
      for (const raw of messages) {
        log(`<< ${imei ?? from} ${printable(raw)}#`);
        const m = parse(raw);

        if (m.type === 'login') {
          if (allowed && !allowed.has(m.imei)) {
            log(`REFUSED ${m.imei} is not in ALLOWED_IMEIS`);
            socket.destroy();
            return;
          }
          if (imei && imei !== m.imei) hub.disconnected(imei, send);
          imei = m.imei;
          const old = sockets.get(imei);
          sockets.set(imei, socket);
          if (old && old !== socket) old.destroy();
          // Normal mode reports every 15 min and power saving every 60.
          socket.setTimeout(idleMinutes * 60_000);
          send(replyTo(m, { timezone }));
          hub.connected(imei, send);
          continue;
        }

        if (!imei) {
          log(`IGNORED ${from} sent ${m.code} before logging in`);
          continue;
        }
        const reply = replyTo(m);
        if (reply) send(reply);
        // Not queued: a slow Wi-Fi lookup must not hold up an SOS behind it.
        const who = imei;
        hub.message(who, m).catch((e) => log(`ERROR ${who} ${m.code} ${e.stack}`));
      }
    });
    socket.on('error', (e) => log(`ERROR ${from} ${e.message}`));
    socket.on('close', () => {
      log(`CLOSE ${imei ?? from}`);
      if (!imei) return;
      hub.disconnected(imei, send);
      if (sockets.get(imei) === socket) sockets.delete(imei);
    });
  });
}
