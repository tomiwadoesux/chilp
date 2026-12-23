import type { Item } from './types';

export function normalize(s: string): string {
  return s
    .toLowerCase()
    .replace(/[^a-z0-9\s]/g, ' ')
    .replace(/\b(a|an|the|some|of|my|our)\b/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
}

function singular(w: string): string {
  if (w.length > 4 && w.endsWith('ies')) return w.slice(0, -3) + 'y';
  if (w.length > 3 && w.endsWith('es') && !w.endsWith('ses')) return w.slice(0, -2);
  if (w.length > 3 && w.endsWith('s') && !w.endsWith('ss')) return w.slice(0, -1);
  return w;
}

export function tokens(s: string): string[] {
  return normalize(s).split(' ').filter(Boolean).map(singular);
}

function levenshtein(a: string, b: string): number {
  const m = a.length;
  const n = b.length;
  const d: number[] = Array.from({ length: n + 1 }, (_, j) => j);
  for (let i = 1; i <= m; i++) {
    let prev = d[0];
    d[0] = i;
    for (let j = 1; j <= n; j++) {
      const tmp = d[j];
      d[j] = Math.min(d[j] + 1, d[j - 1] + 1, prev + (a[i - 1] === b[j - 1] ? 0 : 1));
      prev = tmp;
    }
  }
  return d[n];
}

/** Consonant skeleton: how a word survives a speech model mishearing it ("gary" ~ "garri", "brid" ~ "bread"). */
function skeleton(w: string): string {
  return w[0] + w.slice(1).replace(/[aeiouy]/g, '').replace(/(.)\1+/g, '$1');
}
function soundsLike(t: string, u: string): boolean {
  if (t.length < 4 || u.length < 4 || t[0] !== u[0] || Math.abs(t.length - u.length) > 2) return false;
  const a = skeleton(t), b = skeleton(u);
  return a.length >= 2 && a === b;
}

/** 0..1 similarity between a spoken phrase and an item name. */
export function similarity(spoken: string, name: string): number {
  const a = tokens(spoken);
  const b = tokens(name);
  if (a.length === 0 || b.length === 0) return 0;
  if (a.join(' ') === b.join(' ')) return 1;
  let hits = 0;
  for (const t of a) {
    if (b.some((u) => u === t || (t.length > 3 && u.length > 3 && levenshtein(t, u) <= 1) || soundsLike(t, u))) hits++;
  }
  const precision = hits / a.length;
  const recall = hits / b.length;
  if (hits === 0) return 0;
  // "yogurt" vs "greek yogurt": full precision, half recall → 0.67
  return (2 * precision * recall) / (precision + recall);
}

export type Match = { item: Item; score: number };

/** Returns the best candidates for a spoken item reference, best first. */
export function matchItem(spoken: string, items: Item[], threshold = 0.6): Match[] {
  return items
    .map((item) => ({ item, score: similarity(spoken, item.name) }))
    .filter((m) => m.score >= threshold)
    .sort((x, y) => y.score - x.score);
}

/** One clear winner, or null if none or ambiguous. */
export function resolveItem(spoken: string, items: Item[]): { item: Item | null; ambiguous: Item[] } {
  const m = matchItem(spoken, items);
  if (m.length === 0) return { item: null, ambiguous: [] };
  if (m.length === 1 || m[0].score === 1 || m[0].score - m[1].score >= 0.25) {
    return { item: m[0].item, ambiguous: [] };
  }
  return { item: null, ambiguous: m.map((x) => x.item) };
}
