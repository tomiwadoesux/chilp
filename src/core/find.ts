/** Finding notes from what somebody asks out loud: "what did I say about the landlord" looks for "landlord". Same rules as Find.swift. */
const SMALL = new Set('a about am an and any anything are at can could did do does find for from get had has have how i in is it its list lists look looking me mention mentioned my need needed note notes of on or please put said saved say search show some something tell that the their them there they thing things this to up us was we were what whats when where which who why with wrote write written you your'.split(' '));

/** The words worth looking for. When every word is a small one they are all kept, so "the who" still finds something. */
export function findWords(asked: string): string[] {
  const all = asked.toLowerCase().split(/[^\p{L}\p{N}'’]+/u).map((w) => w.replace(/['’]/g, '')).filter(Boolean);
  const good = all.filter((w) => !SMALL.has(w));
  return good.length ? good : all;
}

const stem = (w: string) => (w.length > 3 && w.endsWith('s') && !w.endsWith('ss') ? w.slice(0, -1) : w);

/** Is this word of a note one of the words asked for? The start of a word counts, so it finds while you type. */
export function sameWord(word: string, asked: string[]): boolean {
  const w = word.toLowerCase().replace(/[^\p{L}\p{N}]/gu, '');
  return !!w && asked.some((a) => w.startsWith(stem(a)));
}

/** How well a note answers: its title counts more than its lines, and more different words more than repeats. 0 is no match. */
export function findScore(title: string, lines: string[], asked: string[]): number {
  if (!asked.length) return 0;
  const has = (text: string, a: string) => text.split(/\s+/).some((w) => sameWord(w, [a]));
  let found = 0, points = 0;
  for (const a of asked) {
    const t = has(title, a), n = lines.filter((l) => has(l, a)).length;
    if (t || n) found += 1;
    points += (t ? 6 : 0) + Math.min(3, n);
  }
  return !found || found * 2 < asked.length ? 0 : found * 10 + points;
}
