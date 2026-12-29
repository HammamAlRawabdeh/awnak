// AMR is the sound format the watch records in.
const NARROW = { magic: Buffer.from('#!AMR\n'), sizes: [12, 13, 15, 17, 19, 20, 26, 31, 5] };
const WIDE = { magic: Buffer.from('#!AMR-WB\n'), sizes: [17, 23, 32, 36, 40, 46, 50, 58, 60, 5] };

/** Counts the 20 ms frames. Returns null if the bytes are not AMR. */
function seconds(audio, { magic, sizes }) {
  let frames = 0;
  for (let i = magic.length; i < audio.length; frames++) {
    const type = (audio[i] >> 3) & 15;
    if (type !== 15 && type !== 14 && sizes[type] === undefined) return null;
    i += 1 + (sizes[type] ?? 0);
  }
  return frames ? frames / 50 : null;
}

/** Makes a playable file: some watches leave out the header. */
export function toAmrFile(raw) {
  if (raw.subarray(0, WIDE.magic.length).equals(WIDE.magic)) return { audio: raw, seconds: seconds(raw, WIDE) };
  const audio = raw.subarray(0, NARROW.magic.length).equals(NARROW.magic) ? raw : Buffer.concat([NARROW.magic, raw]);
  return { audio, seconds: seconds(audio, NARROW) };
}
