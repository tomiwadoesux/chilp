/**
 * How a written note is laid out. The note is one string, a line for each part, with a small mark in front of a line that is
 * more than plain text. Nobody ever sees or types the marks: they are put there by talking. Format.swift follows the same rules.
 *
 *   # Heading   ## Subheading   #~ or ##~ a heading that is folded   > quote   ` typewriter letters
 *   * point   - dash   1. number   [ ] and [x] checklist   (two spaces in front for each step in)   | a | b | a table row, the first one its head
 *   inside a line: **bold** *italic* __underlined__ ~~crossed out~~ ==highlighted== [[Another note]]
 */
export type Span = { t: string; b?: boolean; i?: boolean; u?: boolean; s?: boolean; h?: boolean; link?: boolean };
export type Block =
  | { k: 'gap'; at: number }
  | { k: 'p' | 'quote' | 'mono'; at: number; spans: Span[] }
  | { k: 'h1' | 'h2'; at: number; spans: Span[]; folded: boolean; hidden: number }
  | { k: 'dot' | 'dash' | 'num' | 'check'; at: number; spans: Span[]; deep: number; n: number; on: boolean }
  | { k: 'table'; at: number; head: string[]; rows: string[][] };

const INLINE: [string, 'b' | 'u' | 's' | 'h' | 'i'][] = [['**', 'b'], ['__', 'u'], ['~~', 's'], ['==', 'h'], ['*', 'i']];

/** One line cut where its look changes. A mark with no partner is an ordinary character. */
export function spansOf(text: string, look: Omit<Span, 't'> = {}): Span[] {
  const out: Span[] = [];
  let plain = '';
  const flush = () => { if (plain) out.push({ t: plain, ...look }); plain = ''; };
  for (let i = 0; i < text.length; ) {
    if (text.startsWith('[[', i)) {
      const end = text.indexOf(']]', i + 2);
      if (end > i + 2) { flush(); out.push({ t: text.slice(i + 2, end), ...look, link: true }); i = end + 2; continue; }
    }
    const mark = INLINE.find(([m]) => text.startsWith(m, i));
    if (mark) {
      const [m, key] = mark;
      const end = text.indexOf(m, i + m.length);
      if (end > i + m.length) { flush(); out.push(...spansOf(text.slice(i + m.length, end), { ...look, [key]: true })); i = end + m.length; continue; }
    }
    plain += text[i]; i += 1;
  }
  flush();
  return out;
}
/** A line without its marks. */
export const bare = (line: string) => spansOf(lineOf(line).text).map((s) => s.t).join('');

type Kind = 'gap' | 'p' | 'h1' | 'h2' | 'quote' | 'mono' | 'dot' | 'dash' | 'num' | 'check' | 'row';
type Line = { k: Kind; text: string; deep: number; on: boolean; folded: boolean };
const LISTS: Kind[] = ['dot', 'dash', 'num', 'check'];

function lineOf(raw: string): Line {
  const base = { deep: 0, on: false, folded: false };
  if (!raw.trim()) return { k: 'gap', text: '', ...base };
  let m = raw.match(/^(##?)(~?) (.*)$/);
  if (m) return { k: m[1] === '#' ? 'h1' : 'h2', text: m[3], ...base, folded: !!m[2] };
  if (raw.startsWith('> ')) return { k: 'quote', text: raw.slice(2), ...base };
  if (raw.startsWith('` ')) return { k: 'mono', text: raw.slice(2), ...base };
  if (raw.startsWith('| ')) return { k: 'row', text: raw, ...base };
  m = raw.match(/^((?: {2})*)(\* |- |1\. |\[[ x]\] )(.*)$/);
  if (m) return { k: m[2] === '* ' ? 'dot' : m[2] === '- ' ? 'dash' : m[2] === '1. ' ? 'num' : 'check', text: m[3], deep: m[1].length / 2, on: m[2] === '[x] ', folded: false };
  return { k: 'p', text: raw, ...base };
}
function write(l: Line): string {
  const pad = '  '.repeat(l.deep);
  switch (l.k) {
    case 'gap': return '';
    case 'h1': return `#${l.folded ? '~' : ''} ${l.text}`;
    case 'h2': return `##${l.folded ? '~' : ''} ${l.text}`;
    case 'quote': return `> ${l.text}`;
    case 'mono': return `\` ${l.text}`;
    case 'dot': return `${pad}* ${l.text}`;
    case 'dash': return `${pad}- ${l.text}`;
    case 'num': return `${pad}1. ${l.text}`;
    case 'check': return `${pad}[${l.on ? 'x' : ' '}] ${l.text}`;
    default: return l.text;
  }
}
export const cellsOf = (row: string) => row.replace(/^\| /, '').replace(/ \|$/, '').split(' | ').map((c) => (c === '·' ? '' : c.trim()));
export const rowOf = (cells: string[]) => `| ${cells.map((c) => c.replace(/\|/g, '/').trim() || '·').join(' | ')} |`;

/** What to draw, from top to bottom. A folded heading hides everything up to the next one of its size or larger. */
export function blocksOf(body: string): Block[] {
  const raw = body.split('\n');
  const out: Block[] = [];
  const count: number[] = [];
  let hide: { level: number; head: Extract<Block, { k: 'h1' | 'h2' }> } | null = null;
  for (let at = 0; at < raw.length; at++) {
    const l = lineOf(raw[at]);
    if (l.k === 'h1' || l.k === 'h2') {
      const level = l.k === 'h1' ? 1 : 2;
      if (hide && level > hide.level) { hide.head.hidden += 1; continue; }
      hide = null;
      const b = { k: l.k, at, spans: spansOf(l.text), folded: l.folded, hidden: 0 } as Extract<Block, { k: 'h1' | 'h2' }>;
      out.push(b);
      if (l.folded) hide = { level, head: b };
      count.length = 0;
      continue;
    }
    if (hide) { if (l.k !== 'gap') hide.head.hidden += 1; continue; }
    if (l.k === 'num') { count.length = l.deep + 1; count[l.deep] = (count[l.deep] ?? 0) + 1; } else if (!LISTS.includes(l.k) || l.deep === 0) count.length = 0;
    if (l.k === 'row') {
      const last = out[out.length - 1];
      if (last?.k === 'table') last.rows.push(cellsOf(raw[at]));
      else out.push({ k: 'table', at, head: cellsOf(raw[at]), rows: [] });
    } else if (l.k === 'gap') out.push({ k: 'gap', at });
    else if (LISTS.includes(l.k)) out.push({ k: l.k as 'dot', at, spans: spansOf(l.text), deep: l.deep, n: count[l.deep] ?? 0, on: l.on });
    else out.push({ k: l.k as 'p', at, spans: spansOf(l.text) });
  }
  return out;
}

/** The note as plain text, for sharing and for looking through. */
export function plainBody(body: string): string {
  const n: number[] = [];
  return body.split('\n').map((raw) => {
    const l = lineOf(raw), t = bare(raw), pad = '  '.repeat(l.deep);
    if (l.k === 'num') { n.length = l.deep + 1; n[l.deep] = (n[l.deep] ?? 0) + 1; return `${pad}${n[l.deep]}. ${t}`; }
    if (l.deep === 0) n.length = 0;
    if (l.k === 'row') return cellsOf(raw).filter(Boolean).join(', ');
    if (l.k === 'dot') return `${pad}• ${t}`;
    if (l.k === 'dash') return `${pad}– ${t}`;
    if (l.k === 'check') return `${pad}${l.on ? '[x]' : '[ ]'} ${t}`;
    if (l.k === 'quote') return `“${t}”`;
    return t;
  }).join('\n');
}
/** Every line's own words, with no marks and no gaps. */
export const wordsOf = (body: string): string[] => body.split('\n').flatMap((raw) => { const l = lineOf(raw); return l.k === 'gap' ? [] : l.k === 'row' ? [cellsOf(raw).filter(Boolean).join(', ')] : [bare(raw)]; });

export type Change = {
  body: string;
  /** What happened, in a few words. */
  note: string;
  /** The columns were worked out by simple rules. A language model may do it better from what was really said. */
  ask?: { columns: string[]; lines: string[]; /** How many of the rows at the end these are. */ rows: number };
};

const cap = (t: string) => (t ? t[0].toUpperCase() + t.slice(1) : t);
const tidy = (t: string) => t.trim().replace(/^[,.:;\s]+|[\s,.;:]+$/g, '');
const sentences = (t: string) => t.split(/(?<=[.!?])\s+/).map((x) => x.trim()).filter(Boolean);
const esc = (t: string) => t.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const short = (t: string) => { const w = bare(t).split(/\s+/); return w.length > 5 ? w.slice(0, 5).join(' ') + '…' : w.join(' '); };

/** "one minute eleven" is 1:11, so a time looks like a time in a table. */
const NUM: Record<string, number> = Object.fromEntries('zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen'.split(' ').map((w, i) => [w, i]));
'twenty thirty forty fifty'.split(' ').forEach((w, i) => { NUM[w] = (i + 2) * 10; });
function number(t: string): number | null {
  const w = t.trim().toLowerCase().split(/[\s-]+/).filter(Boolean);
  if (!w.length || w.length > 2) return null;
  if (w.length === 1 && /^\d{1,2}$/.test(w[0])) return Number(w[0]);
  const v = w.map((x) => NUM[x]);
  if (v.some((x) => x === undefined)) return null;
  return v.length === 1 ? v[0] : v[0] >= 20 && v[1] < 10 ? v[0] + v[1] : null;
}
export function clock(t: string): string {
  const m = t.trim().match(/^(.+?) minutes?(?:,? (?:and )?(.+?))?(?: seconds?)?$/i);
  if (!m) return t;
  const a = number(m[1]), b = m[2] ? number(m[2]) : 0;
  return a === null || b === null || b > 59 ? t : `${a}:${String(b).padStart(2, '0')}`;
}

/** What was said for one row, shared out over the columns. Full stops part the cells when there are enough of them, otherwise commas do. */
export function cellsFrom(said: string, n: number): string[] {
  const text = said.trim().replace(/^(?:add|new row|add a row|and)[,:]?\s+/i, '');
  const s = sentences(text).map(tidy);
  let parts = s.length >= n ? [...s.slice(0, n - 1), s.slice(n - 1).join('. ')] : text.split(/,\s*/);
  if (parts.length > n) parts = [...parts.slice(0, n - 1), parts.slice(n - 1).join(', ')];
  while (parts.length < n) parts.push('');
  return parts.map((p, i) => { const c = clock(tidy(p)); return i ? cap(c) : c; });
}

/** Things said together become separate lines: sentences, or the pieces between commas of a single one. */
function split(text: string): string[] {
  const s = sentences(text).map(tidy).filter(Boolean);
  if (s.length > 1) return s;
  return tidy(text).split(/,\s*(?:and\s+)?|\s+and\s+/).map(tidy).filter(Boolean).map(cap);
}

/** The lines that "these" means: the last ones in a row that belong together. */
function these(ls: Line[]): { from: number; to: number } | null {
  let to = ls.length;
  while (to > 0 && ls[to - 1].k === 'gap') to -= 1;
  if (!to) return null;
  const k = ls[to - 1].k;
  if (k === 'h1' || k === 'h2' || k === 'row') return null;
  let from = to - 1;
  while (from > 0 && (ls[from - 1].k === k || (LISTS.includes(k) && LISTS.includes(ls[from - 1].k)))) from -= 1;
  return { from, to };
}

const THESE = '(?:these|those|this|that|them|it|the last (?:part|lines?|ones?))';
const LIST_WORDS: [RegExp, Kind, string][] = [
  [new RegExp(`^(?:make|turn) ${THESE} (?:into )?(?:a )?(?:check ?list|to-? ?do list|tick ?list)$`), 'check', 'Made a checklist'],
  [new RegExp(`^(?:number ${THESE}|(?:make|turn) ${THESE} (?:into )?(?:a )?(?:numbers|numbered(?: list)?))$`), 'num', 'Numbered them'],
  [new RegExp(`^(?:make|turn) ${THESE} (?:into )?(?:a )?(?:points|bullets?(?: points)?|dots|(?:bulleted |bullet )?list)$`), 'dot', 'Made them points'],
  [new RegExp(`^(?:make|turn) ${THESE} (?:into )?dash(?:es|ed list)$`), 'dash', 'Made them dashes'],
];
const LOOKS: [RegExp, string, string][] = [
  [/^(?:make (.+?) (?:in )?bold|bold (.+))$/, '**', 'Made it bold'],
  [/^(?:make (.+?) (?:in )?italics?|italics? on (.+)|italici[sz]e (.+))$/, '*', 'Made it italic'],
  [/^(?:make (.+?) underlined|underline (.+))$/, '__', 'Underlined it'],
  [/^(?:make (.+?) crossed out|(?:cross|strike) (?:out|through) (.+)|cross (.+) out)$/, '~~', 'Crossed it out'],
  [/^(?:make (.+?) highlighted|highlight (.+))$/, '==', 'Highlighted that part'],
];
const THAT = /^(?:that|this|it|that (?:part|line|sentence|bit)|this (?:part|line)|the last (?:part|line|sentence|bit))$/;

/** Puts a mark around words that are already in the note, the last place they were written. */
function mark(ls: Line[], target: string, m: string): boolean {
  const ok = (l: Line) => l.k !== 'gap' && l.k !== 'row';
  if (THAT.test(target)) {
    for (let i = ls.length - 1; i >= 0; i--) {
      if (!ok(ls[i])) continue;
      const s = sentences(ls[i].text), last = s[s.length - 1];
      if (!last) return false;
      ls[i].text = [...s.slice(0, -1), m + last + m].join(' ');
      return true;
    }
    return false;
  }
  for (const words of [target, target.replace(/^(?:the|my|a|an) /, '')]) {
    const find = new RegExp(`(?<![\\p{L}\\p{N}])${esc(words).replace(/\s+/g, '\\s+')}(?![\\p{L}\\p{N}])`, 'giu');
    for (let i = ls.length - 1; i >= 0; i--) {
      if (!ok(ls[i])) continue;
      const all = [...ls[i].text.matchAll(find)], hit = all[all.length - 1];
      if (!hit || hit.index === undefined) continue;
      ls[i].text = ls[i].text.slice(0, hit.index) + m + hit[0] + m + ls[i].text.slice(hit.index + hit[0].length);
      return true;
    }
  }
  return false;
}

const headingAt = (ls: Line[], name: string): number => {
  const key = (t: string) => t.toLowerCase().replace(/[^\p{L}\p{N} ]/gu, '').replace(/^(?:the|my) /, '').trim();
  const q = key(name);
  for (let i = ls.length - 1; i >= 0; i--) if ((ls[i].k === 'h1' || ls[i].k === 'h2') && (THAT.test(name) || (q && (key(bare(ls[i].text)) === q || key(bare(ls[i].text)).startsWith(q))))) return i;
  return -1;
};

/** A spoken change to how the note looks, or null when the words are simply to be written down. `titles`: the other notes, for links. */
export function formatCommand(body: string, said: string, titles: string[] = []): Change | null {
  const whole = said.trim().replace(/\s+/g, ' ');
  const text = whole.replace(/^(?:ok(?:ay)?|now|and|then|so|please|can you|could you)[, ]+/i, '').replace(/[.!?,]+$/, '').replace(/,? please$/i, '');
  const low = text.toLowerCase();
  const ls = body ? body.split('\n').map(lineOf) : [];
  const done = (note: string, ask?: Change['ask']): Change => ({ body: ls.map(write).join('\n'), note, ...(ask ? { ask } : {}) });
  const add = (l: Partial<Line> & { k: Kind; text: string }) => ls.push({ deep: 0, on: false, folded: false, ...l });
  let m: RegExpMatchArray | null;

  // Headings. Without "new" it needs the pause after it, so "heading home now" is still only words.
  if ((m = text.match(/^(?:(?:new|add a|add) )?(?:smaller|small|sub) ?-?heading[,:.]? (.+)$/i)) || (m = text.match(/^(?:(?:new|add a|add) heading[,:.]?|heading[,:.]) (.+)$/i))) {
    const small = /^(?:(?:new|add a|add) )?(?:small|sub)/i.test(text);
    if (ls.length && ls[ls.length - 1].k !== 'gap') add({ k: 'gap', text: '' });
    add({ k: small ? 'h2' : 'h1', text: cap(tidy(m[1])) });
    return done(`New heading, ${short(m[1])}`);
  }
  if ((m = low.match(/^make (?:that|this|it|the last line) a (smaller |small |sub ?-?)?heading$/))) {
    const r = these(ls); if (!r) return null;
    ls[r.to - 1] = { ...ls[r.to - 1], k: m[1] ? 'h2' : 'h1', text: tidy(ls[r.to - 1].text), deep: 0 };
    return done('Made it a heading');
  }

  for (const [re, k, note] of LIST_WORDS) {
    if (!re.test(low)) continue;
    const r = these(ls); if (!r) return null;
    const run = ls.slice(r.from, r.to);
    const parts = run.length === 1 && run[0].k === 'p' ? split(run[0].text) : null;
    ls.splice(r.from, r.to - r.from, ...(parts ? parts.map((t) => ({ k, text: t, deep: 0, on: false, folded: false })) : run.map((l) => ({ ...l, k, text: l.k === 'p' ? tidy(l.text) : l.text }))));
    return done(note);
  }
  if (/^(?:turn|make|put) (?:the|this|that) table (?:back )?(?:in)?to (?:text|lines|words)$/.test(low)) {
    let to = ls.length; while (to > 0 && ls[to - 1].k !== 'row') to -= 1;
    if (!to) return null;
    let from = to - 1; while (from > 0 && ls[from - 1].k === 'row') from -= 1;
    const rows = ls.slice(from, to).map((l) => cellsOf(l.text)).filter((c, i) => i > 0 || c.every((x) => x)).slice(1);
    ls.splice(from, to - from, ...rows.map((c) => ({ k: 'p' as Kind, text: c.filter(Boolean).join(', '), deep: 0, on: false, folded: false })));
    return done('Back to lines');
  }
  if ((m = low.match(new RegExp(`^(?:put|turn|make) ${THESE} (?:in|into|in to|as)? ?(?:a )?table[.,:]?(?: with(?: the columns?)?| columns?)?[.,:]? ?(.*)$`)))) {
    const r = these(ls); if (!r) return null;
    const run = ls.slice(r.from, r.to);
    const lines = run.length === 1 ? sentences(run[0].text).map(tidy) : run.map((l) => tidy(bare(write(l))));
    const named = m[1] ? text.slice(text.length - m[1].length).split(/,\s*(?:and\s+)?|\s+and\s+/i).map(tidy).filter(Boolean).map(cap) : [];
    const n = Math.max(2, Math.min(5, named.length || Math.max(...lines.map((l) => l.split(/,\s*/).length))));
    const head = Array.from({ length: n }, (_, i) => named[i] ?? '');
    const row = (cells: string[]): Line => ({ k: 'row', text: rowOf(cells), deep: 0, on: false, folded: false });
    ls.splice(r.from, r.to - r.from, row(head), ...lines.map((l) => row(cellsFrom(l, n))));
    return done('Made a table', { columns: named, lines, rows: lines.length });
  }
  if (/^(?:delete|remove) the last row$/.test(low)) {
    if (ls[ls.length - 1]?.k !== 'row' || ls[ls.length - 2]?.k !== 'row') return null;
    ls.pop(); return done('Removed the last row');
  }

  if (/^(?:quote (?:that|this|it)|(?:make|put) (?:that|this|it) (?:a |in )?quotes?)$/.test(low)) {
    const r = these(ls); if (!r) return null;
    const l = ls[r.to - 1], s = sentences(l.text);
    // Only the last sentence, when it is part of a longer paragraph.
    if (l.k === 'p' && s.length > 1) { l.text = s.slice(0, -1).join(' '); ls.splice(r.to, 0, { ...l, k: 'quote', text: s[s.length - 1] }); } else ls[r.to - 1] = { ...l, k: 'quote', deep: 0 };
    return done('Made it a quote');
  }
  if (/^(?:make (?:that|this|it) (?:typewriter(?: letters)?|monospaced?|code)|typewriter (?:that|this))$/.test(low)) {
    const r = these(ls); if (!r) return null;
    ls[r.to - 1] = { ...ls[r.to - 1], k: 'mono', text: bare(ls[r.to - 1].text), deep: 0 };
    return done('In typewriter letters');
  }
  if ((m = low.match(/^move (?:that|this|it) (in|out)$/))) {
    const l = ls[ls.length - 1];
    if (!l || !LISTS.includes(l.k)) return null;
    // One step in, a point becomes a dash, as Apple Notes has it.
    const deep = Math.max(0, Math.min(3, l.deep + (m[1] === 'in' ? 1 : -1)));
    ls[ls.length - 1] = { ...l, deep, k: l.k === 'dot' && deep ? 'dash' : l.k === 'dash' && !deep ? 'dot' : l.k };
    return done(m[1] === 'in' ? 'Moved it in' : 'Moved it out');
  }

  if ((m = low.match(/^(fold|unfold|collapse|close up|open up|expand)(?: up| away)? (.+)$/))) {
    const i = headingAt(ls, m[2]);
    if (i < 0) return null;
    const shut = m[1] === 'fold' || m[1] === 'collapse' || m[1] === 'close up';
    ls[i].folded = shut;
    return done(`${shut ? 'Folded' : 'Opened'} ${short(ls[i].text)}`);
  }

  if ((m = low.match(/^(?:tick|check|untick|uncheck)(?: off)? (.+)$/)) && ls.some((l) => l.k === 'check')) {
    const on = !/^un/.test(low), q = m[1].replace(/^(?:the|my) /, '');
    const i = ls.findIndex((l) => l.k === 'check' && (THAT.test(m![1]) ? l.on !== on : bare(l.text).toLowerCase().includes(q)));
    if (i < 0) return null;
    ls[i].on = on;
    return done(`${on ? 'Ticked' : 'Unticked'} ${short(ls[i].text)}`);
  }

  if ((m = low.match(/^(?:add a |put a )?link to (.+)$/))) {
    const q = m[1].replace(/^(?:the|my) /, ''), t = titles.find((x) => x.toLowerCase() === q) ?? titles.find((x) => x.toLowerCase().startsWith(q));
    if (!t) return null;
    const l = ls[ls.length - 1];
    if (l && l.k !== 'gap' && l.k !== 'row') l.text += ` [[${t}]]`; else add({ k: 'p', text: `[[${t}]]` });
    return done(`Linked to ${short(t)}`);
  }

  for (const [re, sign, note] of LOOKS) {
    if (!(m = low.match(re))) continue;
    const target = (m[1] ?? m[2] ?? m[3] ?? '').trim();
    if (!target || /^(?:of|is|was|the way)\b/.test(target)) return null;
    if (mark(ls, target, sign)) return done(note);
    // Clearly an order, but the words are not here. A longer one was meant to be written down.
    return target.split(' ').length <= 3 && ls.length ? { body, note: `“${target}” is not in this note` } : null;
  }
  return null;
}

/** Plain talk goes on from where the note ends: another point, another row, or the same paragraph. */
export function goOn(body: string, said: string): Change {
  const t = said.trim();
  const ls = body ? body.split('\n').map(lineOf) : [];
  const last = ls[ls.length - 1];
  const s = cap(/[.!?…:]$/.test(t) ? t : t + '.');
  if (!last || last.k === 'gap') return { body: body + s, note: 'Added' };
  if (last.k === 'row') {
    let from = ls.length - 1; while (from > 0 && ls[from - 1].k === 'row') from -= 1;
    const head = cellsOf(ls[from].text), cells = cellsFrom(t, head.length);
    const row: Change = { body: `${body}\n${rowOf(cells)}`, note: `Added ${short(cells[0]) || 'a row'}` };
    // Something for every column: it was said clearly, and nobody else needs to look at it.
    return cells.every(Boolean) ? row : { ...row, ask: { columns: head, lines: [t.replace(/^add[,:]?\s+/i, '')], rows: 1 } };
  }
  if (LISTS.includes(last.k)) {
    const parts = split(t.replace(/^(?:add|and)[,:]?\s+/i, '')).map(cap);
    return { body: [body, ...parts.map((x) => write({ ...last, on: false, text: x }))].join('\n'), note: `Added ${parts.length > 2 ? `${parts.length} lines` : parts.join(' and ')}` };
  }
  if (last.k !== 'p') return { body: `${body}\n${s}`, note: 'Added' };
  return { body: `${body} ${s}`, note: 'Added' };
}

/** True when words for a list can only be about how it looks: "new heading, food", "put these in a table". Said to a list, a comma alone would make two things of it. */
export const aboutLooks = (said: string): boolean => {
  const low = said.trim().toLowerCase().replace(/^(?:ok(?:ay)?|now|and|then|so|please|can you|could you)[, ]+/, '').replace(/[.!?,]+$/, '');
  return /^(?:(?:new|add a|add) )?(?:smaller |small |sub ?-?)?heading[,:.] ?\S|^(?:new|add a) (?:smaller |small |sub ?-?)?heading\b|^(?:make|turn|put|number) (?:these|those|this|that|them|it)\b.*\b(?:table|check ?list|numbers?|numbered(?: list)?|points|bullets?|dash(?:es|ed list)|heading)\b|^number (?:these|those|them)$/.test(low);
};

/** The rows at the end, or the whole table, written again from what the model made of the same words. A row that already has something in every column stays as it is. */
export function refineTable(body: string, columns: string[], rows: string[][], replace: number): string | null {
  const ls = body.split('\n').map(lineOf);
  let to = ls.length; while (to > 0 && ls[to - 1].k !== 'row') to -= 1;
  let from = to; while (from > 0 && ls[from - 1].k === 'row') from -= 1;
  if (to - from < replace + 1 || !rows.length || rows.length !== replace) return null;
  const was = cellsOf(ls[from].text), head = was.some(Boolean) ? was : columns.map(cap);
  if (!head.length || rows.some((r) => r.length !== head.length)) return null;
  const old = ls.slice(from + 1, to - replace).map((l) => { const c = cellsOf(l.text); while (c.length < head.length) c.push(''); return c.slice(0, head.length); });
  const all = [head, ...old, ...rows.map((r, k) => {
    const mine = cellsOf(ls[to - replace + k].text);
    return mine.length === head.length && mine.every(Boolean) ? mine : r.map((c, i) => (i ? cap(c.trim()) : c.trim()));
  })];
  ls.splice(from, to - from, ...all.map((c) => ({ k: 'row' as Kind, text: rowOf(c), deep: 0, on: false, folded: false })));
  return ls.map(write).join('\n');
}

/** A tap on a round tick, or on the arrow of a heading. `at` is the line. */
export function touch(body: string, at: number): { body: string; note: string } | null {
  const ls = body.split('\n').map(lineOf), l = ls[at];
  if (l?.k === 'check') { l.on = !l.on; return { body: ls.map(write).join('\n'), note: `${l.on ? 'Ticked' : 'Unticked'} ${short(l.text)}` }; }
  if (l?.k === 'h1' || l?.k === 'h2') { l.folded = !l.folded; return { body: ls.map(write).join('\n'), note: `${l.folded ? 'Folded' : 'Opened'} ${short(l.text)}` }; }
  return null;
}

/** "In my TTG notes, add hey now, one minute eleven": the note that is meant, and what goes in it. */
export function parseAddTo(said: string): { name: string; text: string }[] {
  const t = said.trim().replace(/\s+/g, ' ');
  const out: { name: string; text: string }[] = [];
  let m = t.match(/^(?:in|on|to|under|inside) (?:my |the |our )?(.+?)[,.:]? (?:add|put|write|note)(?: down| that)?[,.:]? (.+)$/i);
  if (m) out.push({ name: m[1], text: m[2] });
  // "Add" is easily heard as "at" or "and", or not at all. The pause after the name says the same thing, and the name still has to be a note's.
  else m = t.match(/^(?:in|on|to|under|inside) (?:my |the |our )(.+?)[,.:] (?:(?:at|and|had|ad)[,.:]? )?(.+)$/i);
  if (m && !out.length) out.push({ name: m[1], text: m[2] });
  m = t.replace(/[.!?]+$/, '').match(/^(?:add|put|write|note)(?: down)?[,:]? (.+) (?:to|in|into|on|under) (?:my |the |our )(.+)$/i);
  if (m) out.push({ name: m[2], text: m[1] });
  return out;
}
