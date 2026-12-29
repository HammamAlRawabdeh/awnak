// Short spoken messages that tell the wearer what a reminder is for. The watch
// itself only shows a general reminder.
import { readFileSync } from 'node:fs';

const load = (name) => readFileSync(new URL(`./speech/${name}.amr`, import.meta.url));

const CLIPS = Object.fromEntries(['ar', 'en'].map((language) =>
  [language, Object.fromEntries(['medicine', 'water', 'move'].map((kind) => [kind, load(`${kind}-${language}`)]))]));

export const speech = (kind, language) => (CLIPS[language] ?? CLIPS.ar)[kind];
