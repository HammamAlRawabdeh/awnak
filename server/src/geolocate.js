// Turns Wi-Fi and cell data into a position. Works with any service that uses
// Google's request format (Google Geolocation API, BeaconDB).

/** `dailyLimit` keeps the bill at zero: 320 a day is under Google's 10,000 free
 *  lookups a month. The last 20% of each day is kept for SOS and falls. */
export function createGeolocator({ url, dailyLimit = 320, fetch = globalThis.fetch, now = Date.now, log = () => {} }) {
  if (!url) return async () => null;
  const cache = new Map();
  let day = '';
  let used = 0;

  return async ({ wifi = [], cells = [] }, { urgent = false } = {}) => {
    // One access point alone is refused by these services for privacy.
    const points = wifi.length >= 2 ? wifi : [];
    if (!points.length && !cells.length) return null;
    const key = [...points.map((w) => w.mac).sort(), ...cells.map((c) => `${c.mcc}.${c.mnc}.${c.lac}.${c.cid}`)].join();
    if (cache.has(key)) return cache.get(key);

    const today = new Date(now()).toISOString().slice(0, 10);
    if (today !== day) {
      day = today;
      used = 0;
    }
    if (used >= (urgent ? dailyLimit : dailyLimit * 0.8)) {
      log(`GEOLOCATE skipped: ${used} lookups today (GEOLOCATE_DAILY_LIMIT=${dailyLimit})`);
      return null;
    }
    used++;

    try {
      const res = await fetch(url, {
        method: 'POST',
        headers: { 'content-type': 'application/json', 'user-agent': 'Awnak-server/1.0' },
        signal: AbortSignal.timeout(8000),
        body: JSON.stringify({
          considerIp: false, // otherwise it could answer with our server's position
          cellTowers: cells.map((c) => ({
            radioType: 'lte', mobileCountryCode: c.mcc, mobileNetworkCode: c.mnc,
            locationAreaCode: c.lac, cellId: c.cid, ...(c.dbm && { signalStrength: c.dbm }),
          })),
          wifiAccessPoints: points.map((w) => ({ macAddress: w.mac, signalStrength: w.dbm })),
        }),
      });
      if (!res.ok && res.status !== 404) {
        log(`GEOLOCATE failed with HTTP ${res.status} ${(await res.text()).slice(0, 200).replace(/\s+/g, ' ')}`);
        return null;
      }
      const data = res.ok ? await res.json() : null;
      const found = data?.location && !data.fallback
        ? { lat: data.location.lat, lon: data.location.lng, accuracy: Math.round(data.accuracy) }
        : null;
      if (cache.size >= 1000) cache.delete(cache.keys().next().value);
      cache.set(key, found);
      log(`GEOLOCATE ${found ? `found, within ${found.accuracy} m` : 'found nothing'}`);
      return found;
    } catch (e) {
      log(`GEOLOCATE failed: ${e.message}`);
      return null;
    }
  };
}
