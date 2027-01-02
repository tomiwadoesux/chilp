import { blocksOf, plainBody, cellsOf, rowOf } from './format';
import type { ListState } from './types';

/**
 * The cloud brain. It is shown the screen, the open note, what was last touched and the titles of the notes, and answers with a
 * short list of actions. It never writes a note itself: the app carries the actions out and can take every one of them back.
 * Brain.swift follows the same rules. The wording of `describeScreen` is part of what was tested: change both, and run the test again.
 */
export type Act = {
  do: string; note?: string; stack?: string; to?: string; query?: string; kind?: string; title?: string; name?: string;
  items?: string[]; text?: string; columns?: string[]; rows?: string[][]; cells?: string[]; which?: string;
  from?: string; item?: string; qty?: string; on?: boolean; question?: string;
};

export type SeenNote = { title: string; stack: string; kind: 'list' | 'text' | 'poem'; body: string; list: ListState; pinned: boolean };
/** What was last added, ticked or written, and in which note. */
export type Touched = { title: string; items?: string[]; row?: boolean; text?: string };
export type Seen = { screen: string; open?: SeenNote | null; touched?: Touched | null; said?: string; found?: string[]; stacks: string[]; notes: { title: string; kind: string; stack: string }[] };

const MOST_ITEMS = 120, MOST_TEXT = 1400, MOST_NOTES = 80, MOST_STACKS = 60;

/** "table" when the note ends in one, so that rows can be added to it. */
export function kindOf(kind: string | undefined, body: string | undefined): string {
  if (kind !== 'text') return kind ?? 'list';
  const last = blocksOf(body ?? '').filter((b) => b.k !== 'gap').pop();
  return last?.k === 'table' ? 'table' : 'text';
}

function inside(n: SeenNote): string {
  if (n.kind === 'list') {
    const all = n.list.items.slice(0, MOST_ITEMS);
    return `list${n.list.grouped ? ', sorted' : ''}\n${all.map((i, k) => `${k + 1}. ${i.checked ? '[x]' : '[ ]'} ${i.name}${i.qty ? ` (${i.qty})` : ''}`).join('\n') || '(empty)'}`;
  }
  if (kindOf(n.kind, n.body) === 'table') {
    const t = blocksOf(n.body).filter((b) => b.k === 'table').pop() as { head: string[]; rows: string[][] };
    const from = Math.max(0, t.rows.length - 40);
    return `table, columns ${t.head.filter(Boolean).join(' / ') || '(none)'}\n${t.rows.slice(from).map((r, i) => `${from + i + 1}. ${r.join(' | ')}`).join('\n') || '(empty)'}`;
  }
  const words = (n.kind === 'poem' ? n.body : plainBody(n.body)).trim();
  // The end of a long note is what somebody is talking about.
  return `${n.kind}\n${words.length > MOST_TEXT ? '… ' + words.slice(-MOST_TEXT) : words || '(empty)'}`;
}

export function describeScreen(w: Seen): string {
  const n = w.open, t = w.touched;
  const out = [`SCREEN: ${n ? `note "${n.title}"${n.stack ? ` in stack ${n.stack}` : ''}${n.pinned ? ', pinned' : ''}` : w.screen}`];
  if (n) out.push(`OPEN NOTE (${inside(n)})`);
  out.push(`LAST TOUCHED: ${t ? `${t.items?.length ? t.items.join(', ') + ' in ' : t.row ? 'the last row of ' : t.text ? `"${t.text.slice(0, 80)}" in ` : ''}"${t.title}"` : 'nothing yet'}`);
  if (w.said) out.push(`LAST SAID: ${w.said.slice(0, 300)}`);
  if (w.found?.length) out.push(`FOUND: ${w.found.slice(0, 5).join('; ')}`);
  out.push(`STACKS: ${w.stacks.slice(0, MOST_STACKS).join(', ')}`);
  out.push(`NOTES, newest first: ${w.notes.slice(0, MOST_NOTES).map((x) => `${x.title} (${x.kind}, ${x.stack})`).join('; ')}`);
  return out.join('\n');
}

const TEXTS = ['do', 'note', 'stack', 'to', 'query', 'kind', 'title', 'name', 'text', 'which', 'from', 'item', 'qty', 'question'] as const;

/** Whatever came back, made into actions with the right kinds of values. Anything else in it is dropped. */
export function parseActs(raw: unknown): Act[] {
  const all = Array.isArray(raw) ? raw : (raw as any)?.actions;
  if (!Array.isArray(all)) return [];
  const words = (v: unknown) => (Array.isArray(v) ? v.filter((x) => typeof x === 'string' || typeof x === 'number').map((x) => String(x).trim()).filter(Boolean) : undefined);
  const row = (v: unknown) => (Array.isArray(v) ? v.map((x) => (typeof x === 'string' || typeof x === 'number' ? String(x).trim() : '')) : undefined);
  const out: Act[] = [];
  for (const a of all.slice(0, 12)) {
    if (!a || typeof a !== 'object' || typeof (a as any).do !== 'string') continue;
    const x: any = {};
    for (const k of TEXTS) if (typeof a[k] === 'string' || typeof a[k] === 'number') { const t = String(a[k]).trim(); if (t && t !== '<UNKNOWN>') x[k] = t; }
    if (typeof a.on === 'boolean') x.on = a.on;
    for (const k of ['items', 'columns'] as const) { const v = words(a[k]); if (v?.length) x[k] = v; }
    if (Array.isArray(a.cells)) x.cells = row(a.cells);
    if (Array.isArray(a.rows)) x.rows = a.rows.map(row).filter(Boolean);
    // One thing given as "item" is the same as a list of one.
    if (['add', 'tick', 'untick', 'remove'].includes(x.do) && !x.items && x.item) x.items = [x.item];
    out.push(x);
  }
  return out;
}

const plainWords = (s: string) => s.toLowerCase().replace(/['’]/g, '').split(/[^\p{L}\p{N}]+/u).filter((x) => x && !/^(um|uh|er|so|okay|please|and|the|a|an)$/.test(x));

/** The person's own words, whenever the model only copied them out. Its version is used when it left something out on purpose, as after "no, I mean". */
export function ownWords(said: string, text: string): string {
  const x = plainWords(said), y = plainWords(text);
  if (!y.length) return said;
  const bag = new Map<string, number>();
  for (const t of y) bag.set(t, (bag.get(t) ?? 0) + 1);
  let hit = 0;
  for (const t of x) if ((bag.get(t) ?? 0) > 0) { bag.set(t, bag.get(t)! - 1); hit += 1; }
  return hit / Math.max(1, x.length) >= 0.8 && hit / y.length >= 0.8 ? said : text;
}

const count = (s: string) => s.split(/\s+/).filter(Boolean).length;
const ORDER = /^(?:(?:ok(?:ay)?|so|please|now|and|then|oh|no|wait|hey|abeg|can you|could you|help me)[,.]? )*(?:delete|remove|erase|scratch|scrap|undo|take|move|put|send|call|name|rename|title|pin|unpin|open|close|go|find|search|look|show|new|make|start|create|stop|clear|change|turn|sort|add|tick|untick|cross|bring)\b/i;

/**
 * Should this phrase go to the cloud brain at all? Long talk is writing, and it stays exactly as it was said.
 * In a text note or a poem that is true of any longer phrase that does not begin like an order.
 */
export function needsBrain(said: string, open: { kind: string } | null): boolean {
  const n = count(said);
  if (!n || n > 60 || said.length > 600) return false;
  return !(open && open.kind !== 'list' && n > 12 && !ORDER.test(said.trim()));
}

/** The things that are always said the same way. They are done at once, with no need to ask anybody. */
export function plainOrder(said: string): 'home' | 'back' | 'undo' | null {
  const s = said.trim().toLowerCase().replace(/[.!?,]+$/, '').replace(/^(?:ok(?:ay)?|please|now)[, ]+/, '').replace(/,? please$/, '');
  if (/^(?:(?:go|take me) )?(?:back )?home$/.test(s)) return 'home';
  if (/^(?:go )?back$/.test(s)) return 'back';
  return /^(?:undo|undo (?:that|it|this)|take (?:that|it) back)$/.test(s) ? 'undo' : null;
}

/** "Call this rent", "rename it to slow start": the name the person gives the open note. "Call it a day" and "call this number" are only words. */
export function givenName(said: string): string | null {
  const s = said.trim().replace(/[.!?,]+$/, '').replace(/^(?:ok(?:ay)?|please|now|and|then|can you)[, ]+/i, '').replace(/,? please$/i, '');
  const m = s.match(/^(?:rename|name|title) (?:this|that|it)(?: note| node| list| poem| one)?(?: to| as)? (.+)$/i) ?? s.match(/^call (?:this|it|that)(?: note| node| list| poem| one)? (.+)$/i);
  if (!m || /^and\b/i.test(m[1]) || m[1].split(/\s+/).length > 6) return null;
  return /^call /i.test(s) && /^(?:a (?:day|night)|quits|off|even|back|again|in|out|up|number|guy|man|woman|person|lady|boy|girl|place|shop|company|client|people|today|tomorrow|now|later)\b/i.test(m[1]) ? null : m[1];
}

const ORDINAL = ['first', 'second', 'third', 'fourth', 'fifth', 'sixth', 'seventh', 'eighth', 'ninth', 'tenth'];
const CARDINAL = ['one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', 'ten'];
const numberIn = (t: string): number => { const w = t.replace(/(?<=\d)(?:st|nd|rd|th)$/, ''); return /^\d+$/.test(w) ? Number(w) : ORDINAL.indexOf(w) + 1 || CARDINAL.indexOf(w) + 1; };

/** "Remove the last two", "tick number three": counting is done here, because a language model miscounts. The rows that are meant, by name. */
export function counted(said: string, names: string[]): { do: 'tick' | 'untick' | 'remove'; items: string[] } | null {
  const s = said.trim().toLowerCase().replace(/[.!?,]+$/, '').replace(/^(?:ok(?:ay)?|please|now|and|then|can you)[, ]+/, '').replace(/,? please$/, '');
  const m = s.match(/^(tick|check|cross|mark|untick|uncheck|remove|delete|take|scratch)(?: off| out)? (?:the |my )?(.+?)(?: (?:off|out))?(?: (?:on|from|off|in|of) (?:the|this|my) list)?$/);
  if (!m) return null;
  const n = ORDINAL.concat(CARDINAL).join('|') + '|\\d+(?:st|nd|rd|th)?', thing = '(?: (?:items?|ones?|things?|lines?))?';
  let k: RegExpMatchArray | null, from = -1, to = -1;
  if ((k = m[2].match(new RegExp(`^(first|top|last|bottom)(?: (${CARDINAL.join('|')}|\\d+))?${thing}(?: listed)?$`)))) {
    const c = k[2] ? numberIn(k[2]) : 1;
    if (c > names.length) return null;
    [from, to] = k[1] === 'first' || k[1] === 'top' ? [0, c] : [names.length - c, names.length];
  } else if ((k = m[2].match(new RegExp(`^(?:item|number|line|thing)(?: number)? (${n})$`))) || (k = m[2].match(new RegExp(`^(${ORDINAL.join('|')}|\\d+(?:st|nd|rd|th)) (?:item|one|thing|line)$`)))) {
    from = numberIn(k[1]) - 1; to = from + 1;
  }
  if (from < 0 || to > names.length) return null;
  return { do: /^un/.test(m[1]) ? 'untick' : /^(?:remove|delete|take|scratch)/.test(m[1]) || (m[1] === 'cross' && / out\b/.test(s)) ? 'remove' : 'tick', items: names.slice(from, to) };
}

// ---------- a table inside a note

const isRow = (l: string) => l.startsWith('| ');
function lastTable(ls: string[]): [number, number] | null {
  let to = ls.length;
  while (to > 0 && !isRow(ls[to - 1])) to -= 1;
  if (!to) return null;
  let from = to - 1;
  while (from > 0 && isRow(ls[from - 1])) from -= 1;
  return [from, to];
}

/** One more row, with as many cells as there are columns. Null when the note has no table. */
export function addRow(body: string, cells: string[]): string | null {
  const ls = body.split('\n'), at = lastTable(ls);
  if (!at || !cells.some(Boolean)) return null;
  const n = cellsOf(ls[at[0]]).length;
  const own = cells.length > n ? [...cells.slice(0, n - 1), cells.slice(n - 1).filter(Boolean).join(', ')] : [...cells, ...Array(n - cells.length).fill('')];
  ls.splice(at[1], 0, rowOf(own));
  return ls.join('\n');
}

/** Takes a row out: by its number, or the last one. */
export function dropRow(body: string, which?: string): { body: string; row: string } | null {
  const ls = body.split('\n'), at = lastTable(ls);
  if (!at) return null;
  const n = !which || which === 'last' ? at[1] - at[0] - 1 : Number(which);
  if (!Number.isInteger(n) || n < 1 || at[0] + n >= at[1]) return null;
  const [gone] = ls.splice(at[0] + n, 1);
  return { body: ls.join('\n'), row: cellsOf(gone).filter(Boolean)[0] ?? 'a row' };
}

/** A new table as the text of a note. Rows are made as wide as the head. */
export function tableBody(columns: string[], rows: string[][]): string {
  const n = Math.max(2, Math.min(6, columns.length || Math.max(0, ...rows.map((r) => r.length))));
  const fit = (r: string[]) => Array.from({ length: n }, (_, i) => (i === n - 1 ? r.slice(i).filter(Boolean).join(', ') : r[i]) ?? '');
  const cap = (t: string) => (t ? t[0].toUpperCase() + t.slice(1) : t);
  return [rowOf(fit(columns.map(cap))), ...rows.filter((r) => r.some(Boolean)).map((r) => rowOf(fit(r).map(cap)))].join('\n');
}
