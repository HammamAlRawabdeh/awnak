import { mkdirSync, readFileSync } from 'node:fs';
import { dirname } from 'node:path';
import { openDb } from './db.js';
import { createHub } from './hub.js';
import { createWatchServer } from './watch-server.js';
import { createApi } from './api.js';
import { createPush } from './push.js';
import { createGeolocator } from './geolocate.js';

const env = process.env;
const log = (line) => console.log(`${new Date().toISOString()} ${line}`);
const dbPath = env.DB_PATH || 'data/awnak.db';
const retentionDays = Number(env.RETENTION_DAYS || 30);

mkdirSync(dirname(dbPath), { recursive: true });
const db = openDb(dbPath);

let account = null;
if (env.FIREBASE_SERVICE_ACCOUNT) {
  try {
    account = JSON.parse(readFileSync(env.FIREBASE_SERVICE_ACCOUNT, 'utf8'));
  } catch (e) {
    log(`WARNING push alerts are off: ${e.message}`);
  }
}

const push = createPush({ db, account, log });
const geolocate = createGeolocator({ url: env.GEOLOCATE_URL, dailyLimit: Number(env.GEOLOCATE_DAILY_LIMIT || 320), log });
const timezone = Number(env.TIMEZONE || 3);
const hub = createHub({ db, push, geolocate, retentionDays, timezone, log });
const allowed = env.ALLOWED_IMEIS ? new Set(env.ALLOWED_IMEIS.split(',').map((s) => s.trim())) : null;

const watchPort = Number(env.WATCH_PORT || 5088);
const apiPort = Number(env.API_PORT || 8080);
createWatchServer({ hub, allowed, timezone, log })
  .listen(watchPort, () => log(`Watches connect to TCP port ${watchPort}`));
createApi({ db, hub, push, retentionDays, timezone, contactEmail: env.CONTACT_EMAIL, trustProxy: env.TRUST_PROXY === '1', log })
  .listen(apiPort, () => log(`App API on port ${apiPort}. Push alerts: ${push.enabled ? 'on' : 'off'}. Wi-Fi/cell lookup: ${env.GEOLOCATE_URL ? 'on' : 'off'}`));

hub.purge();
setInterval(() => hub.tick(), 5000);
setInterval(() => hub.purge(), 6 * 60 * 60_000);
for (const signal of ['SIGINT', 'SIGTERM']) process.on(signal, () => { db.close(); process.exit(0); });
