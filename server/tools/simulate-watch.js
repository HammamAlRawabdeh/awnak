// Pretends to be an L16PRO, for trying the app without the real watch.
//   node tools/simulate-watch.js [host] [port] [imei]
// Then type: sos, fall, health, voice, danger, move, away (2 km), battery 15, quit
import net from 'node:net';
import readline from 'node:readline';

const [host = '127.0.0.1', port = '5088', imei = '353456789012345'] = process.argv.slice(2);
let lat = 31.9539; // Amman
let lon = 35.9106;
let battery = 76;
let steps = 1240;

const pad = (n, w, d = 0) => n.toFixed(d).padStart(w, '0');
const dm = (v, w) => `${pad(Math.floor(v), w)}${pad((v % 1) * 60, 7, 4)}`;
const gps = () => {
  const t = new Date().toISOString().replace(/\D/g, '');
  return `${t.slice(2, 8)}A${dm(lat, 2)}N${dm(lon, 3)}E000.0${t.slice(8, 14)}000.00060009${pad(battery, 3)}00001,416,1,9520,3671`;
};

const socket = net.connect(Number(port), host, () => {
  send(`IWAP00${imei}#`);
  heartbeat();
  move();
  health();
  setInterval(heartbeat, 60_000);
});
const send = (m) => { console.log(`watch  >> ${m}`); socket.write(m); };
const heartbeat = () => send(`IWAP03,060009${pad(battery, 3)}00001,${(steps += 25)},30#`);
const move = () => {
  lat += (Math.random() - 0.5) / 500;
  lon += (Math.random() - 0.5) / 500;
  send(`IWAP01${gps()},#`);
};
const rnd = (a, b) => Math.round(a + Math.random() * (b - a));
const health = () => send(`IWAPHP,${rnd(66, 88)},${rnd(112, 128)},${rnd(72, 82)},${rnd(95, 99)},,,,,,,,#`);

// A voice message in packets, each sent after the previous one is acknowledged.
let packets = [];
const nextPacket = () => { const p = packets.shift(); if (p) { console.log(`watch  >> ${p.slice(0, 40)}...`); socket.write(p, 'latin1'); } };
const voice = () => {
  const frame = (i) => Buffer.from([0x3c, ...Array.from({ length: 31 }, (_, k) => (i * 31 + k * 7) % 256)]);
  const audio = Buffer.concat([Buffer.from('#!AMR\n'), ...Array.from({ length: 150 }, (_, i) => frame(i))]).toString('latin1');
  const stamp = new Date().toISOString().replace(/\D/g, '').slice(0, 14);
  const total = Math.ceil(audio.length / 1024);
  packets = Array.from({ length: total }, (_, i) => {
    const data = audio.slice(i * 1024, (i + 1) * 1024);
    return `IWAP07,${stamp},${total},${i + 1},${data.length},${data}#`;
  });
  nextPacket();
};

socket.setEncoding('latin1');
socket.on('data', (d) => {
  for (const m of d.split('#').filter(Boolean)) {
    console.log(`server >> ${m}#`);
    if (m.startsWith('IWBP07')) { nextPacket(); continue; }
    if (m.startsWith('IWBP28')) {
      const [, name, extra, total, index] = m.split(',');
      send(`IWAP28,${name},${extra},${total},${index},1#`);
      continue;
    }
    const [code, , journal, ...rest] = m.slice(2).split(',');
    if (journal === undefined || code === 'BP00') continue; // a plain acknowledgement
    send(`IWA${code.slice(1)},${[journal, ...rest].join(',')}#`);
    if (code === 'BP16') setTimeout(move, 1500);
    if (/^BPX[LYZ]$/.test(code)) setTimeout(health, 1500);
  }
});
socket.on('close', () => { console.log('Disconnected'); process.exit(); });
socket.on('error', (e) => console.log(e.message));

readline.createInterface({ input: process.stdin }).on('line', (line) => {
  const [cmd, arg] = line.trim().split(' ');
  if (cmd === 'sos') send(`IWAP10${gps()},01,en,00,#`);
  else if (cmd === 'fall') send(`IWAP10${gps()},05,en,00,#`);
  else if (cmd === 'health') health();
  else if (cmd === 'voice') voice();
  else if (cmd === 'danger') send('IWAPHP,72,120,80,86,,,,,,,,#');
  else if (cmd === 'move') move();
  else if (cmd === 'away') { lat += 0.02; move(); }
  else if (cmd === 'battery') { battery = Number(arg); heartbeat(); }
  else if (cmd === 'quit') socket.end();
});
