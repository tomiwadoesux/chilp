import { sectionFor } from './sections';

/** Titles are short: at most five words and 32 letters. Title.swift follows the same rules. */
const MOST_WORDS = 5, MOST = 32;
const DANGLING = new Set('a an and at but by for from in into is my of on or so than that the then to was with your'.split(' '));
const FILLER = /^(?:(?:ok(?:ay)?|so|um+|uh+|er+|well|right|yeah|and|then|also|like|you know|i mean|i think|i guess|note to self|remember(?: to| that)?|don['’]t forget(?: to| that)?|i (?:need|want|have) to|we (?:need|want|have) to)[,.]?\s+)+/i;
const FOOD = new Set(['Produce', 'Dairy & eggs', 'Bakery', 'Meat & fish', 'Pantry', 'Beverages', 'Frozen']);
const cap = (t: string) => (t ? t[0].toUpperCase() + t.slice(1) : t);

/** Whatever a model answered, made into something that fits. Empty when there is nothing usable in it. */
export function cleanTitle(raw: string): string {
  let t = raw.split('\n').map((l) => l.trim()).find(Boolean) ?? '';
  t = t.replace(/^(?:title|name)\s*:\s*/i, '').replace(/[*_#`~=|[\]]/g, '').replace(/^["'“”‘’]+|["'“”‘’]+$/g, '').replace(/\s+/g, ' ').trim();
  const words = t.split(' ').slice(0, MOST_WORDS);
  while (words.length > 1 && (words.join(' ').length > MOST || DANGLING.has(words[words.length - 1].toLowerCase().replace(/[^\p{L}]/gu, '')))) words.pop();
  return cap(words.join(' ').slice(0, MOST + 8).replace(/[\s.,;:!?…-]+$/, ''));
}

/** A title without any model: what a list is mostly made of, or how the note begins. */
export function quickTitle(items: string[], lines: string[]): string {
  if (items.length) {
    const food = items.filter((i) => FOOD.has(sectionFor(i))).length;
    if (items.length >= 3 && food * 10 >= items.length * 6) return 'Groceries';
    return items.length === 1 ? cleanTitle(items[0]) : items.length === 2 && (items[0] + items[1]).length < MOST - 5 ? cap(`${items[0]} and ${items[1].toLowerCase()}`) : `${cleanTitle(items[0])} and ${items.length - 1} more`;
  }
  const first = (lines[0] ?? '').replace(FILLER, '');
  // The first few words up to a pause, when there is one early on.
  const start = first.split(/[,.;:!?]/)[0];
  return cleanTitle(start.split(' ').length >= 2 ? start : first);
}
