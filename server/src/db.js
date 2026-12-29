import { DatabaseSync } from 'node:sqlite';

const SCHEMA = `
PRAGMA journal_mode = WAL;
PRAGMA foreign_keys = ON;
CREATE TABLE IF NOT EXISTS users (
  id INTEGER PRIMARY KEY, email TEXT NOT NULL UNIQUE, name TEXT NOT NULL,
  password TEXT NOT NULL, created_at INTEGER NOT NULL);
CREATE TABLE IF NOT EXISTS sessions (
  token_hash TEXT PRIMARY KEY, user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  push_token TEXT, language TEXT NOT NULL DEFAULT 'en', last_used INTEGER NOT NULL);
CREATE TABLE IF NOT EXISTS watches (
  imei TEXT PRIMARY KEY, owner_id INTEGER REFERENCES users(id) ON DELETE SET NULL,
  name TEXT, last_seen INTEGER, battery INTEGER, signal INTEGER, steps INTEGER, steps_at INTEGER,
  low_battery_sent INTEGER NOT NULL DEFAULT 0,
  sos_numbers TEXT NOT NULL DEFAULT '[]', mode TEXT);
CREATE TABLE IF NOT EXISTS locations (
  id INTEGER PRIMARY KEY, imei TEXT NOT NULL REFERENCES watches(imei) ON DELETE CASCADE,
  lat REAL NOT NULL, lon REAL NOT NULL, accuracy REAL, source TEXT NOT NULL, at INTEGER NOT NULL);
CREATE INDEX IF NOT EXISTS locations_latest ON locations(imei, at);
CREATE TABLE IF NOT EXISTS health (
  id INTEGER PRIMARY KEY, imei TEXT NOT NULL REFERENCES watches(imei) ON DELETE CASCADE,
  kind TEXT NOT NULL, value INTEGER NOT NULL, value2 INTEGER, at INTEGER NOT NULL);
CREATE INDEX IF NOT EXISTS health_latest ON health(imei, kind, at);
CREATE TABLE IF NOT EXISTS alerts (
  id INTEGER PRIMARY KEY, imei TEXT NOT NULL REFERENCES watches(imei) ON DELETE CASCADE,
  kind TEXT NOT NULL, detail TEXT, lat REAL, lon REAL, location_at INTEGER,
  at INTEGER NOT NULL, seen_at INTEGER);
CREATE INDEX IF NOT EXISTS alerts_latest ON alerts(imei, at);
CREATE TABLE IF NOT EXISTS commands (
  id INTEGER PRIMARY KEY, imei TEXT NOT NULL REFERENCES watches(imei) ON DELETE CASCADE,
  type TEXT NOT NULL, params TEXT NOT NULL, state TEXT NOT NULL,
  created_at INTEGER NOT NULL, sent_at INTEGER, sends INTEGER NOT NULL DEFAULT 0);
CREATE TABLE IF NOT EXISTS voice (
  id INTEGER PRIMARY KEY, imei TEXT NOT NULL REFERENCES watches(imei) ON DELETE CASCADE,
  stamp TEXT NOT NULL, audio BLOB NOT NULL, seconds REAL, at INTEGER NOT NULL, heard_at INTEGER,
  UNIQUE (imei, stamp));
CREATE TABLE IF NOT EXISTS voice_packets (
  imei TEXT NOT NULL REFERENCES watches(imei) ON DELETE CASCADE, stamp TEXT NOT NULL,
  number INTEGER NOT NULL, data BLOB NOT NULL, at INTEGER NOT NULL,
  PRIMARY KEY (imei, stamp, number));
CREATE TABLE IF NOT EXISTS caregivers (
  imei TEXT NOT NULL REFERENCES watches(imei) ON DELETE CASCADE,
  user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  role TEXT NOT NULL, PRIMARY KEY (imei, user_id));
CREATE TABLE IF NOT EXISTS invites (
  code_hash TEXT PRIMARY KEY, imei TEXT NOT NULL REFERENCES watches(imei) ON DELETE CASCADE,
  role TEXT NOT NULL, expires_at INTEGER NOT NULL);
CREATE TABLE IF NOT EXISTS zones (
  id INTEGER PRIMARY KEY, imei TEXT NOT NULL REFERENCES watches(imei) ON DELETE CASCADE,
  name TEXT NOT NULL, lat REAL NOT NULL, lon REAL NOT NULL, radius INTEGER NOT NULL, inside INTEGER);
CREATE TABLE IF NOT EXISTS reports (
  id INTEGER PRIMARY KEY, imei TEXT NOT NULL REFERENCES watches(imei) ON DELETE CASCADE,
  steps INTEGER NOT NULL, battery INTEGER, at INTEGER NOT NULL);
CREATE INDEX IF NOT EXISTS reports_latest ON reports(imei, at);
CREATE TABLE IF NOT EXISTS steps (
  imei TEXT NOT NULL REFERENCES watches(imei) ON DELETE CASCADE, day TEXT NOT NULL,
  steps INTEGER NOT NULL, PRIMARY KEY (imei, day));
CREATE TABLE IF NOT EXISTS clips (
  id INTEGER PRIMARY KEY, imei TEXT NOT NULL REFERENCES watches(imei) ON DELETE CASCADE,
  audio BLOB NOT NULL, seconds REAL NOT NULL, at INTEGER NOT NULL);
CREATE INDEX IF NOT EXISTS commands_open ON commands(imei, state);
`;

// Columns added after the first release, for databases that already exist.
const ADDED = [
  ['watches', 'gps_boost_until', 'INTEGER'], // GPS is on for a while after "Locate now" or an SOS
  ['watches', 'report_at', 'INTEGER'], // last position report of any kind
  ['watches', 'report_gps', 'INTEGER'], // 1 if that report had a GPS fix
  ['watches', 'last_call', "TEXT NOT NULL DEFAULT 'number'"], // who the watch calls last: 'number' or '911'
  ['watches', 'final_number', 'TEXT'],
  ['watches', 'phone', 'TEXT'], // number of the SIM in the watch
  ['watches', 'contacts', "TEXT NOT NULL DEFAULT '[]'"],
  ['watches', 'contacts_only', 'INTEGER NOT NULL DEFAULT 0'],
  ['watches', 'reminders', "TEXT NOT NULL DEFAULT '[]'"],
  ['watches', 'reminders_spoken', 'INTEGER NOT NULL DEFAULT 1'], // say aloud what a reminder is for
  ['watches', 'measure_every', 'INTEGER NOT NULL DEFAULT 0'], // minutes between automatic measurements, 0 is off
  ['watches', 'rechecks', "TEXT NOT NULL DEFAULT '{}'"], // very dangerous readings waiting for a second one
  ['watches', 'fall_level', 'TEXT'], // off, low, medium or high; null until the family chooses
  ['alerts', 'seen_by', 'TEXT'],
  ['alerts', 'repeats', 'INTEGER NOT NULL DEFAULT 0'],
];

/** Thin wrapper over node:sqlite that caches prepared statements. */
export function openDb(path) {
  const db = new DatabaseSync(path);
  db.exec(SCHEMA);
  for (const [table, column, type] of ADDED) {
    const exists = db.prepare(`PRAGMA table_info(${table})`).all().some((c) => c.name === column);
    if (exists) continue;
    db.exec(`ALTER TABLE ${table} ADD COLUMN ${column} ${type}`);
    if (column === 'final_number') {
      // The third SOS number was the last one called, so it becomes the final number.
      db.exec(`UPDATE watches SET final_number = json_extract(sos_numbers, '$[2]'), sos_numbers = json_remove(sos_numbers, '$[2]')
               WHERE json_array_length(sos_numbers) = 3`);
    }
  }
  const cache = new Map();
  const prepare = (sql) => {
    if (!cache.has(sql)) cache.set(sql, db.prepare(sql));
    return cache.get(sql);
  };
  return {
    get: (sql, ...args) => prepare(sql).get(...args),
    all: (sql, ...args) => prepare(sql).all(...args),
    run: (sql, ...args) => prepare(sql).run(...args),
    tx(fn) {
      db.exec('BEGIN IMMEDIATE');
      try {
        const result = fn();
        db.exec('COMMIT');
        return result;
      } catch (e) {
        db.exec('ROLLBACK');
        throw e;
      }
    },
    close: () => db.close(),
  };
}
