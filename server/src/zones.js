const RAD = Math.PI / 180;

/** Metres between two points. */
export function distance(a, b) {
  const h = Math.sin(((b.lat - a.lat) * RAD) / 2) ** 2
    + Math.cos(a.lat * RAD) * Math.cos(b.lat * RAD) * Math.sin(((b.lon - a.lon) * RAD) / 2) ** 2;
  return 2 * 6_371_000 * Math.asin(Math.min(1, Math.sqrt(h)));
}

/** true inside, false outside, null when the position is not precise enough to say. */
export function isInside(zone, place) {
  const d = distance(zone, place);
  const margin = place.source === 'gps' ? 30 : (place.accuracy ?? 1000);
  if (d - margin > zone.radius) return false;
  // A rough position (a cell tower) must not count as "back home".
  return d <= zone.radius && margin <= Math.max(zone.radius, 100) ? true : null;
}
