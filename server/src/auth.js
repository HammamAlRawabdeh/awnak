import { createHash, randomBytes, scrypt as scryptCb, timingSafeEqual } from 'node:crypto';
import { promisify } from 'node:util';

const scrypt = promisify(scryptCb);

export async function hashPassword(password) {
  const salt = randomBytes(16);
  return `${salt.toString('hex')}:${(await scrypt(password, salt, 32)).toString('hex')}`;
}

export async function checkPassword(password, stored) {
  const [salt, hash] = stored.split(':').map((h) => Buffer.from(h, 'hex'));
  return timingSafeEqual(hash, await scrypt(password, salt, 32));
}

export const newToken = () => randomBytes(32).toString('base64url');
/** Eight characters without look-alikes, easy to read out over the phone. */
export const newCode = () => Array.from(randomBytes(8), (b) => 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'[b % 32]).join('');
export const hashToken = (t) => createHash('sha256').update(t).digest('hex');

/** Allows `max` attempts per key in each window. */
export function createLimiter(max, windowMs, now = Date.now) {
  const hits = new Map();
  return (key) => {
    const t = now();
    if (hits.size > 10_000) for (const [k, h] of hits) if (h.until < t) hits.delete(k);
    const h = hits.get(key);
    if (!h || h.until < t) {
      hits.set(key, { n: 1, until: t + windowMs });
      return true;
    }
    return ++h.n <= max;
  };
}
