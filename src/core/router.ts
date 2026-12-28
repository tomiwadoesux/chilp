import type { Op } from './types';

/**
 * Deterministic router. Handles the everyday phrasings in code, in under a
 * millisecond, and returns null for anything it is not sure about so the
 * model can take over. The model is the fallback, not the engine.
 */

const NUMBER_WORDS: Record<string, string> = {
  one: '1', two: '2', three: '3', four: '4', five: '5', six: '6', seven: '7', eight: '8', nine: '9', ten: '10',
  'a dozen': '12', 'half a dozen': '6', 'a couple of': '2', 'a couple': '2', 'a few': '3',
};

const UNITS = '(?:cartons?|bottles?|packs?|packets?|bags?|boxes?|tins?|cans?|loaves?|loaf|dozen|kg|kilos?|litres?|liters?|pieces?|bunch(?:es)?|cups?|sachets?|crates?|tubers?|heads?|jars?|gallons?|pints?|dozens?)';

const COMPOUNDS = ['mac and cheese', 'fish and chips', 'rice and beans', 'beans and rice', 'salt and pepper', 'bread and butter', 'rice and stew', 'peanut butter and jelly', 'gin and tonic', 'cream and sugar', 'oil and vinegar', 'macaroni and cheese'];

function splitItems(s: string): string[] {
  let t = s;
  for (const c of COMPOUNDS) t = t.replace(new RegExp(c.replace(' and ', '\\s+and\\s+'), 'gi'), (m) => m.replace(/\s+and\s+/i, '\u0001'));
  return t
    .replace(/\s+(and|plus|&)\s+/g, ', ')
    .replace(/\s+too$/i, '')
    .replace(/\s+as well$/i, '')
    .split(/\s*,\s*/)
    .map((x) => x.replace(/\u0001/g, ' and ').trim().replace(/^(?:some|the)\s+/i, '').replace(/^(?:a|an)\s+(?!dozen|couple|few)/i, ''))
    .filter((x) => x && !/^(also|too|as well)$/i.test(x));
}

export function parseItem(raw: string): { name: string; qty?: string } {
  let s = raw.trim();
  for (const [w, n] of Object.entries(NUMBER_WORDS)) {
    const re = new RegExp(`^${w}\\s+`, 'i');
    if (re.test(s)) { s = s.replace(re, `${n} `); break; }
  }
  s = s.replace(/^dozen\s+/i, '12 ');
  const m = s.match(new RegExp(`^(\\d+)\\s+(${UNITS})?\\s*(?:of\\s+)?(.+)$`, 'i'));
  if (m) {
    const qty = m[2] ? `${m[1]} ${m[2]}` : m[1];
    return { name: m[3].trim(), qty };
  }
  return { name: s };
}

const STRIP_TAIL = /\s+(?:to|on|onto|in)\s+(?:the\s+|my\s+|our\s+)?(?:list|grocery list|shopping list)\s*$/i;
const STRIP_LEAD = /^(?:xchilp|x chilp|ex chilp|hey xchilp|ok xchilp|okay xchilp|chilp|chup|chop|hey chilp|ok chilp|okay chilp|please|can you|could you|let's|lets|also|and|then|now|oh|um|uh|so|yeah|okay|ok|actually|i think|great|perfect|alright|right|well|hmm)[,\s]+|^(?:no|nah|nope|wait)[,]\s+/i;

/** Words that mean this clause is not a plain "add" and the router should not guess. */
const HANDS_OFF = /\b(open|find|search|where|what|which|when|read|show|merge|move|rename|change|swap|replace|instead|make it|note|remind|reminder|folder|title|call it|new list|how many|is there|do i have|did i)\b/i;

export function stripLead(s: string): string {
  let prev = '';
  while (prev !== s) { prev = s; s = s.replace(STRIP_LEAD, ''); }
  return s.trim();
}

/** "the first two", "everything", "the rest" need the list in front of them: model's job. */
const VAGUE = /\b(first|second|third|last|top|bottom|everything|all|rest|both|those|these|that one|this one|\d+(?:st|nd|rd|th)|half|most)\b|^(?:it|them|that)$/;
function concrete(items: string[]): boolean {
  return items.length > 0 && items.every((i) => !VAGUE.test(i));
}

/** Things that are never a shopping item: fillers, commands said alone, half sentences. */
const NOT_AN_ITEM = /^(?:um+|uh+|er+|hmm+|so|yes|yeah|yep|no|nope|ok|okay|hello|hi|hey|what|huh|wait|done|and|then|or|a|an|the|it|that|this|them|i|i have|i dont know|i don'?t know|xchilp|x chilp|ex chilp|chilp|chup|chop|add|put|get|buy|tick|check|remove|delete|take|take off|sort|sort it|sort by|clear|undo|move|rename|uncheck|nothing|everything|something|anything)$/i;
function sane(items: { name: string }[]): boolean {
  return items.length > 0 && items.every((i) => {
    const n = i.name.trim();
    if (!n || n.length > 60 || NOT_AN_ITEM.test(n)) return false;
    if (/^[\d\s.-]+$/.test(n) || /^-/.test(n)) return false;                 // only numbers
    if (/\b(?:and|then|or)$/i.test(n)) return false;                          // trailing half sentence
    if (/^(?:take|undo|clear|sort|tick|remove|delete|check)\b/i.test(n)) return false; // a command, misheard
    const w = n.toLowerCase().split(/\s+/);
    if (w.length > 1 && new Set(w).size === 1) return false;                  // "milk milk milk"
    return true;
  });
}

/** What "this", "that" and "it" point at: the newest item still open, and the newest ticked one. */
export type Pointers = { last?: string; lastChecked?: string };

export function pointersFor(items: { name: string; checked: boolean }[]): Pointers {
  const open = items.filter((i) => !i.checked);
  const done = items.filter((i) => i.checked);
  return { last: (open[open.length - 1] ?? items[items.length - 1])?.name, lastChecked: done[done.length - 1]?.name };
}

function parseClause(raw: string, ctx: Pointers = {}): Op | null {
  let s = stripLead(raw.trim().replace(/[.!?]+$/, '')).replace(STRIP_TAIL, '').trim();
  if (!s) return null;
  const lower = s.toLowerCase();

  // take the last thing back: "delete that", "bring it back", "scratch that"
  if (/^(undo|undo (that|this|it)|(put|bring|take) (it|that|this) back|(delete|remove|erase) (that|this|it)( one)?|scratch (that|this)|restore (it|that|this)|never ?mind|cancel( that)?|oops|that'?s wrong|not that( one)?)$/.test(lower)) return { op: 'undo' };
  // "tick this", "that one is done": the newest open item
  if (/^(?:tick|check|mark|cross)(?: off)? (?:this|that|it)(?: one)?(?: off| done| as done)?$|^(?:this|that)(?: one)? is done$|^done with (?:this|that|it)$/.test(lower)) return ctx.last ? { op: 'check', items: [ctx.last] } : null;
  if (/^(?:untick|uncheck|unmark|un-tick) (?:this|that|it)(?: one)?$/.test(lower)) return ctx.lastChecked ? { op: 'uncheck', items: [ctx.lastChecked] } : null;
  // "sort it", "sort the list", and back again
  if (/^(?:sort|organi[sz]e|group|arrange|tidy)(?: (?:it|this|that|them|these|(?:the|this|my) list))?(?: out| up)?$/.test(lower)) return { op: 'regroup', by: 'section' };
  if (/^(?:unsort|unsort (?:it|this|that)|(?:put (?:it|them) )?back in (?:the )?(?:original |spoken )?order|original order)$/.test(lower)) return { op: 'regroup', by: 'none' };
  if (/^(clear|empty|wipe|reset)( the| my)?( whole)?( list)?$|^start (over|again|fresh)$|^delete everything$/.test(lower)) return { op: 'clear' };

  if (/(separate|group|sort|organi[sz]e|split|arrange|break)\b.*\b(section|aisle|isle|categor(y|ies)|store|shop|department)/.test(lower)) return { op: 'regroup', by: 'section' };
  if (/^(ungroup|flatten|no (more )?(groups|sections)|remove (the )?(groups|sections)|one list)/.test(lower)) return { op: 'regroup', by: 'none' };

  let m: RegExpMatchArray | null;

  // uncheck / put back
  if ((m = lower.match(/^(?:uncheck|untick|un-tick|unmark)\s+(.+)$/))) { const it = splitItems(m[1]); return concrete(it) ? { op: 'uncheck', items: it } : null; }
  if ((m = lower.match(/^put\s+(.+?)\s+back(?: on)?$/))) { const it = splitItems(m[1]); return concrete(it) ? { op: 'uncheck', items: it } : null; }

  // remove
  if ((m = lower.match(/^(?:remove|delete|drop|scratch|cross out|take off|forget)\s+(.+)$/))) { const it = splitItems(m[1]); return concrete(it) ? { op: 'remove', items: it } : null; }
  if ((m = lower.match(/^take\s+(.+?)\s+off(?: the list| it)?$/))) { const it = splitItems(m[1]); return concrete(it) ? { op: 'remove', items: it } : null; }
  if ((m = lower.match(/^(?:i|we) (?:don'?t|do not) need\s+(.+?)(?: any ?more| after all)?$/))) { const it = splitItems(m[1]); return concrete(it) ? { op: 'remove', items: it } : null; }

  // check off
  if ((m = lower.match(/^(?:tick|check|check off|tick off|mark|mark off|cross off|done with|done|got|bought|grabbed|picked up|found|have got|got the)\s+(?:off\s+)?(.+)$/))) {
    const rest = m[1].replace(/^(?:the|off the|off)\s+/, '').replace(/\s+(?:done|off|already|as done)$/, '');
    { const it = splitItems(rest); return concrete(it) ? { op: 'check', items: it } : null; }
  }
  if ((m = lower.match(/^(?:actually\s+|i think\s+|oh\s+)*(?:i|we)(?:'ve| have|'ve got| already have| got| have already got)\s+(?:already\s+)?(?:got\s+)?(.+?)(?:\s+already|\s+at home|\s+in the (?:house|fridge))?$/))) {
    { const it = splitItems(m[1]); return concrete(it) ? { op: 'check', items: it } : null; }
  }
  if ((m = lower.match(/^(.+?)\s+(?:is|are)\s+(?:done|bought|in the (?:cart|trolley|basket))$/))) { const it = splitItems(m[1]); return concrete(it) ? { op: 'check', items: it } : null; }

  // a correction inside the clause is the model's job
  const CORRECTION = /\b(no|nope|actually|i mean|not|instead|rather|wait|except|but|without|never)\b/;

  // explicit add
  if ((m = lower.match(/^(?:add|put|get|buy|grab|pick up|include|i need|we need|need|i want|we want|let me get|don'?t forget|remember)\s+(.+)$/))) {
    const rest = m[1].replace(/^(?:me|us)\s+/, '').replace(/^(?:some|the)\s+/, '').replace(/^(?:a|an)\s+(?!dozen|couple|few)/, '');
    if (HANDS_OFF.test(rest) || CORRECTION.test(rest)) return null;
    const added = splitItems(rest).map(parseItem);
    return sane(added) ? { op: 'add', items: added } : null;
  }

  // bare list of things: "milk, eggs and bananas"
  if (HANDS_OFF.test(lower) || CORRECTION.test(lower)) return null;
  const items = splitItems(s);
  if (items.length === 0 || items.some((i) => i.split(' ').length > 5)) return null;
  const bare = items.map(parseItem);
  return sane(bare) ? { op: 'add', items: bare } : null;
}

/** Split an utterance into clauses the router can take one at a time. */
const CMD = '(?:add|put|get|buy|grab|tick|check|mark|cross|remove|delete|take|drop|uncheck|untick|sort|separate|group|organi[sz]e|split|clear|undo|unsort|untick|bring|scratch|rename|change|move|i have|i already|we have|done)';

export function splitClauses(text: string): string[] {
  const t = stripLead(text.replace(/\s+/g, ' ').trim());
  return t
    .split(new RegExp(`(?:[.;!?]\\s+|,?\\s+(?:and\\s+)?then\\s+|,?\\s+and\\s+(?=${CMD}\\b)|,\\s+(?=${CMD}\\b))`, 'i'))
    .map((c) => c.trim())
    .filter(Boolean);
}

/** Returns ops for the whole utterance, or null if any clause is unclear. */
export function route(text: string, ctx: Pointers = {}): Op[] | null {
  // Cut off in the middle: "oat milk, eggs, tomatoes, and."
  const clauses = splitClauses(text.replace(/,?\s+(?:and|or|um+|uh+)[\s.,…]*$/i, ''));
  if (clauses.length === 0) return null;
  const ops: Op[] = [];
  for (const c of clauses) {
    const op = parseClause(c, ctx);
    if (!op) return null;
    ops.push(op);
  }
  return ops;
}
