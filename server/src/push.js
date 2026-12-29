// Push alerts through Firebase Cloud Messaging (HTTP v1).
import { createSign } from 'node:crypto';

const TEXT = {
  en: {
    sos: (n) => ['SOS', `${n} pressed the SOS button. Tap to see the location.`],
    fall: (n) => ['Possible fall', `${n} may have fallen. Tap to see the location.`],
    not_worn: (n) => ['Watch not worn', `${n} is not wearing the watch.`],
    low_battery: (n) => ['Low battery', `The battery of ${n}'s watch is low.`],
    voice: (n) => ['New voice message', `${n} sent a voice message.`],
    health: (n, reading) => ['Very dangerous reading', `${n}: ${reading}. Tap to call and check on them.`],
    zone_exit: (n, zone) => ['Left a safe zone', `${n} left ${zone}. Tap to see the location.`],
    zone_enter: (n, zone) => ['Back in a safe zone', `${n} arrived at ${zone}.`],
    other: (n) => ['Watch alert', `${n}'s watch sent an alert.`],
  },
  ar: {
    sos: (n) => ['نداء استغاثة SOS', `${n}: تم الضغط على زر الاستغاثة. اضغط لعرض الموقع.`],
    fall: (n) => ['احتمال سقوط', `${n}: احتمال حدوث سقوط. اضغط لعرض الموقع.`],
    not_worn: (n) => ['الساعة غير ملبوسة', `${n}: الساعة غير ملبوسة حالياً.`],
    low_battery: (n) => ['البطارية منخفضة', `${n}: بطارية الساعة منخفضة.`],
    voice: (n) => ['رسالة صوتية جديدة', `${n}: وصلت رسالة صوتية.`],
    health: (n, reading) => ['قراءة خطيرة جداً', `${n}: ${reading}. اضغط للاتصال والاطمئنان.`],
    zone_exit: (n, zone) => ['خروج من المنطقة الآمنة', `${n}: خروج من ${zone}. اضغط لعرض الموقع.`],
    zone_enter: (n, zone) => ['عودة إلى المنطقة الآمنة', `${n}: وصول إلى ${zone}.`],
    other: (n) => ['تنبيه من الساعة', `${n}: أرسلت الساعة تنبيهاً.`],
  },
};

const READING = {
  en: { heart_rate: (v) => `heart rate ${v}`, blood_pressure: (v) => `blood pressure ${v}`, spo2: (v) => `blood oxygen ${v}%` },
  ar: { heart_rate: (v) => `نبض القلب ${v}`, blood_pressure: (v) => `ضغط الدم \u2066${v}\u2069`, spo2: (v) => `أكسجين الدم ${v}%` },
};
/** A health alert's detail is kind|value|confirmed or single. */
const describe = (a, language) => {
  if (a.kind !== 'health') return a.detail;
  const [kind, value] = a.detail.split('|');
  return (READING[language] ?? READING.en)[kind](value);
};

const b64 = (v) => Buffer.from(typeof v === 'string' ? v : JSON.stringify(v)).toString('base64url');

export function createPush({ db, account, fetch = globalThis.fetch, log = () => {} }) {
  if (!account) {
    return { enabled: false, alert: async () => log('PUSH skipped: no Firebase service account configured') };
  }
  let token = null;

  async function accessToken() {
    if (token && token.expires > Date.now() + 60_000) return token.value;
    const iat = Math.floor(Date.now() / 1000);
    const unsigned = `${b64({ alg: 'RS256', typ: 'JWT' })}.${b64({
      iss: account.client_email, scope: 'https://www.googleapis.com/auth/firebase.messaging',
      aud: account.token_uri, iat, exp: iat + 3600,
    })}`;
    const signature = createSign('RSA-SHA256').update(unsigned).sign(account.private_key, 'base64url');
    const res = await fetch(account.token_uri, {
      method: 'POST',
      body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion: `${unsigned}.${signature}` }),
      signal: AbortSignal.timeout(10_000),
    });
    if (!res.ok) throw new Error(`Google sign-in failed with HTTP ${res.status}`);
    const data = await res.json();
    token = { value: data.access_token, expires: Date.now() + data.expires_in * 1000 };
    return token.value;
  }

  async function sendOne(s, a) {
    const [title, body] = (TEXT[s.language] ?? TEXT.en)[a.kind](a.name, describe(a, s.language));
    const message = {
      token: s.push_token,
      notification: { title, body },
      data: { imei: a.imei, kind: a.kind, alert: String(a.id) },
      android: { priority: 'high', notification: { channel_id: 'alerts', sound: 'default' } },
    };
    for (let attempt = 1; ; attempt++) {
      try {
        const res = await fetch(`https://fcm.googleapis.com/v1/projects/${account.project_id}/messages:send`, {
          method: 'POST',
          headers: { authorization: `Bearer ${await accessToken()}`, 'content-type': 'application/json' },
          body: JSON.stringify({ message }),
          signal: AbortSignal.timeout(10_000),
        });
        if (res.ok) return log(`PUSH sent ${a.kind} for ${a.imei}`);
        if (res.status === 404) { // the app was uninstalled
          db.run('UPDATE sessions SET push_token = NULL WHERE push_token = ?', s.push_token);
          return;
        }
        if (res.status === 401) token = null;
        throw new Error(`HTTP ${res.status} ${(await res.text()).slice(0, 200)}`);
      } catch (e) {
        log(`PUSH attempt ${attempt} failed: ${e.message}`);
        if (attempt === 3) return;
        await new Promise((r) => setTimeout(r, attempt * 1000));
      }
    }
  }

  return {
    enabled: true,
    async alert(userId, a) {
      const sessions = db.all('SELECT DISTINCT push_token, language FROM sessions WHERE user_id = ? AND push_token IS NOT NULL', userId);
      if (!sessions.length) log(`PUSH no signed-in phone for ${a.imei}`);
      await Promise.all(sessions.map((s) => sendOne(s, a)));
    },
  };
}
