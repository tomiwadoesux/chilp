import { addRow, counted, describeScreen, dropRow, givenName, kindOf, needsBrain, ownWords, plainOrder, tableBody, type Act, type Seen } from '../core/brain';
import { parseAppCommand, resolveName } from '../core/appcmd';
import { findScore, findWords } from '../core/find';
import { blocksOf, cellsFrom, formatCommand, parseAddTo } from '../core/format';
import { tokens } from '../core/fuzzy';
import { parseItem } from '../core/router';
import { isWritten, linesOf, useStore, type Note, type Route } from '../store';
import { logSaid } from '../log';
import { cloudBrain } from './cloud';

/** How long "it" and "and eggs" still mean what was said before. */
const FRESH = 5 * 60_000;
const newest = () => [...useStore.getState().notes].sort((a, b) => b.updatedAt - a.updatedAt);
const cap = (t: string) => (t ? t[0].toUpperCase() + t.slice(1) : t);
const openOne = (): Note | null => { const s = useStore.getState(); return s.notes.find((n) => n.id === s.currentNoteId()) ?? null; };

/** What the brain is shown. */
export function seen(): Seen {
  const s = useStore.getState(), n = openOne(), top = s.path[s.path.length - 1], now = Date.now();
  const t = s.touched && now - s.touched.at < FRESH ? s.touched : null, title = t && s.notes.find((x) => x.id === t.id)?.title;
  const words = top?.name === 'search' ? findWords(s.searchQuery) : [];
  const place = (r?: Route) => (!r ? 'home' : r.name === 'folder' ? `stack ${r.folder}` : r.name === 'folders' ? 'stacks' : r.name === 'shelf' ? `shelf ${r.shelf}` : r.name);
  return {
    screen: place(top),
    open: n && { title: n.title, stack: n.folder, kind: n.kind ?? 'list', body: n.body ?? '', list: n.list, pinned: n.pinned },
    touched: t && title ? { title, items: t.items, row: t.row, text: t.text } : null,
    said: s.saidLast && now - s.saidLast.at < FRESH ? s.saidLast.text : undefined,
    found: words.length ? s.notes.map((x) => ({ x, k: findScore(x.title, linesOf(x), words) })).filter((h) => h.k > 0).sort((a, b) => b.k - a.k || b.x.updatedAt - a.x.updatedAt).map((h) => h.x.title) : undefined,
    stacks: s.folderList().map((f) => f.name),
    notes: newest().map((x) => ({ title: x.title, kind: kindOf(x.kind, x.body), stack: x.folder })),
  };
}

export type Outcome = {
  ok: boolean;
  /** What happened, or why it did not, in a few words. */
  note: string;
  /** Can be taken back. */
  changed: boolean;
  /** A question for the person. */
  ask?: string;
  /** The note that was made or added to. */
  target?: string;
  /** That note is new. */
  made?: boolean;
  /** The page has already moved: something was opened, or looked for. */
  moved: boolean;
  /** Nothing in the answer could be used. */
  empty: boolean;
};

/** Is there something for every column of the note's table in these words? */
const fills = (body: string, text: string): boolean => {
  const head = [...blocksOf(body)].reverse().find((b) => b.k === 'table');
  return head?.k === 'table' && cellsFrom(text, head.head.length).every(Boolean);
};

/** A note by the name the brain gave. Before anything is taken away the name has to fit one note and no other. */
function named(title: string | undefined, sure = false): Note | null {
  if (!title) return openOne();
  const all = newest(), key = (t: string) => tokens(t).join(' ') || t.toLowerCase().trim();
  const exact = all.find((n) => n.title.toLowerCase() === title.toLowerCase()) ?? all.find((n) => key(n.title) === key(title));
  if (exact) return exact;
  const near = all.filter((n) => key(n.title).includes(key(title)));
  if (sure) return near.length === 1 ? near[0] : null;
  const t = resolveName(title, all.map((n) => n.title));
  return all.find((n) => n.title === t) ?? null;
}

/** Does what the brain answered. `quiet`: said into the New note button, so a new note is not opened here but handed over to. */
export function carryOut(acts: Act[], said: string, quiet = false): Outcome {
  const st = () => useStore.getState();
  const out: Outcome = { ok: false, note: '', changed: false, moved: false, empty: true };
  const problems: string[] = [];
  const go = (path: Route[]) => { st().set({ path, editing: false, selected: [] }); out.moved = true; };
  const did = (note: string, id?: string) => { out.ok = true; if (note) out.note = note; if (id) out.target = id; };
  const touch = (id: string, t: { items?: string[]; row?: boolean; text?: string } = {}) => st().set({ touched: { id, ...t, at: Date.now() } });
  const stackFor = (name: string): string => resolveName(name.replace(/\s+stack$/i, ''), st().folderList().map((f) => f.name)) ?? (st().addFolder(cap(name)), cap(name));
  const missing = (a: Act) => { problems.push(a.note ? `Nothing called “${a.note}”` : 'Open a note first'); };
  /** One thing that is added: "2 tins of milk" is milk, two tins. */
  const thing = (t: string) => { const i = parseItem(t); return { ...i, name: i.name }; };

  /** Something for a note that is not there yet: "add five dollars to my expenses" starts it. */
  const fresh = (a: Act, kind: 'list' | 'text'): Note | null => {
    if (!a.note || !(a.items || a.text)) return null;
    const n = st().addNote(st().currentFolder() ?? st().prefs.place, cap(a.note), kind);
    out.made = true;
    if (!quiet) go([...st().path.filter((r) => r.name !== 'note'), { name: 'note', id: n.id }]);
    return n;
  };

  // Taking back comes before anything new, and is a step of its own.
  let rest = acts;
  while (rest[0]?.do === 'undo') {
    rest = rest.slice(1); out.empty = false;
    if (st().undo(st().currentNoteId() ?? '')) did('Undone'); else problems.push('Nothing to undo');
  }

  st().oneStep(() => {
    for (const a of rest) {
      out.empty = false;
      switch (a.do) {
        case 'open': {
          if (a.stack && !a.note) {
            const f = resolveName(a.stack.replace(/\s+stack$/i, ''), st().folderList().map((x) => x.name));
            if (f) { go([{ name: 'folder', folder: f }]); did(`Opened ${f}`); } else problems.push(`Nothing called “${a.stack}”`);
            break;
          }
          const n = a.note ? named(a.note) : null;
          if (!n) { missing(a); break; }
          if (n.id !== st().currentNoteId()) go([{ name: 'note', id: n.id }]);
          did(`Opened ${n.title}`);
          break;
        }
        case 'go': {
          if (a.to === 'back') { go(st().path.slice(0, -1)); did('Back'); }
          else if (a.to === 'recent') { go([{ name: 'recent' }]); did('Recent notes'); }
          else if (a.to === 'stacks') { go([{ name: 'folders' }]); did('Stacks'); }
          else { go([]); did('Home'); }
          break;
        }
        case 'find': {
          if (!a.query) break;
          const top = st().path[st().path.length - 1];
          st().set({ searchQuery: a.query });
          go(top?.name === 'search' ? st().path : [...st().path, { name: 'search' }]);
          did(`Looking for “${a.query}”`);
          break;
        }
        case 'new_stack': {
          const name = a.name ?? a.title ?? a.stack;
          if (!name) { problems.push('What should it be called?'); break; }
          st().addFolder(cap(name));
          const f = st().folderList().find((x) => x.name.toLowerCase() === name.toLowerCase())?.name ?? cap(name);
          go([{ name: 'folder', folder: f }]); did(`Made the stack ${f}`);
          break;
        }
        case 'new_note': {
          const kind = a.kind === 'table' || (!a.kind && a.columns) ? 'table' : a.kind === 'poem' ? 'poem' : a.kind === 'text' || (!a.kind && !a.items && (!!a.text || !/\blist\b/i.test(said))) ? 'text' : 'list';
          const where = a.stack ? stackFor(a.stack) : st().currentFolder() ?? st().prefs.place;
          const n = st().addNote(where, a.title && cap(a.title), kind === 'table' ? 'text' : kind);
          if (kind === 'table') { if (a.columns || a.rows?.length) st().reshape(n.id, tableBody(a.columns ?? [], a.rows ?? []), ''); }
          else if (kind === 'list') { const things = (a.items ?? (a.text ? [a.text] : [])).map(thing); if (things.length) st().work(n.id, [{ op: 'add', items: things }]); }
          else if (a.text || a.items) st().jot(n.id, ownWords(said, a.text ?? a.items!.join(', ')));
          touch(n.id, a.items ? { items: a.items.slice(-1).map((x) => cap(thing(x).name)) } : {});
          if (!quiet) go([...st().path.filter((r) => r.name !== 'note'), { name: 'note', id: n.id }]);
          did(`New ${kind === 'text' ? 'note' : kind} in ${where}`, n.id); out.made = true;
          break;
        }
        case 'add': {
          const n = named(a.note) ?? fresh(a, 'list');
          if (!n || !a.items) { if (!n) missing(a); break; }
          if (isWritten(n)) { st().jot(n.id, a.items.join(', ')); touch(n.id, { text: a.items.join(', ') }); did(st().change, n.id); break; }
          const things = a.items.map(thing), r = st().work(n.id, [{ op: 'add', items: things }]);
          if (r.ok) { touch(n.id, { items: things.map((x) => cap(x.name)) }); did(r.note, n.id); } else problems.push(r.note);
          break;
        }
        case 'write': {
          const t = a.text ?? a.items?.join(', '), open = openOne(), n = named(a.note) ?? (open && isWritten(open) ? open : t ? fresh(a, 'text') : null);
          if (!n || !t) { if (!n) missing(a); break; }
          const words = rest.length === 1 ? ownWords(said, t) : t;
          if (isWritten(n)) { st().jot(n.id, words); did(st().change, n.id); } else did(st().work(n.id, [{ op: 'add', items: [{ name: t }] }]).note, n.id);
          touch(n.id, { text: words });
          break;
        }
        case 'row': {
          const n = named(a.note), cells = a.cells ?? a.items;
          if (!n || !cells) { if (!n) missing(a); break; }
          const body = isWritten(n) ? addRow(n.body ?? '', cells.map((c, i) => (i ? cap(c) : c))) : null;
          if (!body) { problems.push(`${n.title} has no table`); break; }
          st().reshape(n.id, body, `Added ${cells.find(Boolean)}`); touch(n.id, { row: true }); did(st().change, n.id);
          break;
        }
        case 'delete_row': {
          const n = named(a.note), r = n && isWritten(n) ? dropRow(n.body ?? '', a.which) : null;
          if (!n) { missing(a); break; }
          if (!r) { problems.push('There is no such row'); break; }
          st().reshape(n.id, r.body, `Removed ${r.row}`); did(st().change, n.id);
          break;
        }
        case 'tick': case 'untick': case 'remove': {
          const n = named(a.note);
          if (!n || !a.items) { if (!n) missing(a); break; }
          if (isWritten(n)) {
            let any = false;
            for (const i of a.items) { const c = a.do === 'remove' ? null : formatCommand(n.body ?? '', `${a.do} ${i}`); if (c) { st().reshape(n.id, c.body, c.note); any = true; } }
            if (any) did(st().change, n.id); else problems.push(`“${a.items[0]}” is not a line in ${n.title}`);
            break;
          }
          const r = st().work(n.id, [{ op: a.do === 'tick' ? 'check' : a.do === 'untick' ? 'uncheck' : 'remove', items: a.items }]);
          if (r.ok) { touch(n.id, { items: a.items }); did(r.note, n.id); } else problems.push(r.note);
          break;
        }
        case 'rename_item': {
          const n = named(a.note);
          if (!n || !a.from) { if (!n) missing(a); break; }
          const to = a.to ? parseItem(a.to) : null, qty = a.qty ?? to?.qty;
          const r = st().work(n.id, [{ op: 'rename', from: a.from, to: to?.name ?? a.from, qty }]);
          if (r.ok) { touch(n.id, { items: [cap(to?.name ?? a.from)] }); did(to && to.name.toLowerCase() !== a.from.toLowerCase() ? r.note : `${cap(a.from)}: ${qty ?? ''}`, n.id); if (r.ok) st().set({ change: out.note }); } else problems.push(r.note);
          break;
        }
        case 'move_item': {
          const n = named(a.note);
          if (!n || !a.item) { if (!n) missing(a); break; }
          const r = st().work(n.id, [{ op: 'move', item: a.item, to: a.to === 'bottom' ? 'bottom' : 'top' }]);
          if (r.ok) did(r.note, n.id); else problems.push(r.note);
          break;
        }
        case 'sort': {
          const n = named(a.note);
          if (!n || isWritten(n)) { if (!n) missing(a); else problems.push('Only a list can be sorted'); break; }
          did(st().work(n.id, [{ op: 'regroup', by: a.on === false ? 'none' : 'section' }]).note, n.id);
          break;
        }
        case 'clear': {
          const n = named(a.note, true);
          if (!n) { missing(a); break; }
          if (isWritten(n)) { st().reshape(n.id, '', 'Cleared the note'); did('Cleared the note', n.id); } else did(st().work(n.id, [{ op: 'clear' }]).note, n.id);
          break;
        }
        case 'delete_last': {
          const n = named(a.note);
          if (!n) { missing(a); break; }
          if (isWritten(n)) { st().say(n.id, 'delete that'); did(st().change, n.id); }
          else { const last = n.list.items[n.list.items.length - 1]; if (last) did(st().work(n.id, [{ op: 'remove', items: [last.name] }]).note, n.id); }
          break;
        }
        case 'rename_note': {
          const n = named(a.note);
          if (!n || !a.title) { if (!n) missing(a); break; }
          st().setTitle(n.id, cap(a.title)); touch(n.id); did(`Renamed to ${cap(a.title)}`);
          break;
        }
        case 'move_note': {
          const n = named(a.note);
          if (!n || !a.stack) { if (!n) missing(a); break; }
          const f = stackFor(a.stack);
          st().edit(n.id, (x) => ({ ...x, folder: f, updatedAt: Date.now() })); touch(n.id); did(`Moved to ${f}`);
          break;
        }
        case 'pin': {
          const n = named(a.note);
          if (!n) { missing(a); break; }
          const want = a.on !== false;
          if (n.pinned !== want && !st().togglePin(n.id)) { problems.push('Three notes are pinned already'); break; }
          did(want ? 'Pinned' : 'Unpinned');
          break;
        }
        case 'delete_note': {
          const n = named(a.note, true);
          if (!n) { missing(a); break; }
          st().deleteNote(n.id); did(`Deleted ${n.title}`);
          if (out.target === n.id) out.target = undefined;
          break;
        }
        case 'rename_stack': {
          const f = a.stack && resolveName(a.stack, st().folderList().map((x) => x.name));
          if (!f || !a.title || !st().renameFolder(f, cap(a.title))) { problems.push(f ? 'There is a stack with that name' : `Nothing called “${a.stack ?? ''}”`); break; }
          st().set({ path: st().path.map((r) => (r.name === 'folder' && r.folder === f ? { ...r, folder: cap(a.title!) } : r)) });
          did(`Renamed to ${cap(a.title)}`);
          break;
        }
        case 'delete_stack': {
          const f = a.stack && st().folderList().find((x) => tokens(x.name).join(' ') === tokens(a.stack!).join(' '))?.name;
          if (!f) { problems.push(`Nothing called “${a.stack ?? ''}”`); break; }
          st().deleteFolders([f]);
          st().set({ path: st().path.filter((r) => !(r.name === 'folder' && r.folder === f) && !(r.name === 'note' && !st().notes.some((n) => n.id === r.id))) });
          did(`Deleted ${f} and its notes`);
          break;
        }
        case 'ask': out.ask = a.question ?? 'Which one do you mean?'; break;
        case 'nothing': out.empty = acts.length === 1; break;
      }
    }
  });
  const before = out.note;
  if (!out.ok) out.note = problems.join('. ');
  else if (problems.length) out.note = `${before}. ${problems.join('. ')}`;
  if (out.target) st().nameSoon(out.target);
  return out;
}

/**
 * What needs no thinking, done on the phone at once: going home or back, taking back, "in my TTG notes, add…", how the open note
 * looks, and shelves. Null when it is none of these.
 */
export function atOnce(said: string, quiet = false): Outcome | null {
  const st = () => useStore.getState(), here = openOne();
  const done = (note: string, o: Partial<Outcome> = {}): Outcome => {
    st().set({ saidLast: { text: said, at: Date.now() } });
    return { ok: true, note, changed: false, moved: false, empty: false, ...o };
  };
  const order = plainOrder(said);
  if (order === 'home') { st().set({ path: [] }); return done('Home', { moved: true }); }
  if (order === 'back') { st().set({ path: st().path.slice(0, -1) }); return done('Back', { moved: true }); }
  if (order === 'undo') return st().undo(here?.id ?? '') ? done('Undone') : done('Nothing to undo', { ok: false });

  // A row for a table goes at once only when there is clearly something for every column.
  const to = parseAddTo(said).map((c) => ({ c, n: st().meant(c.name, quiet ? null : here?.id) })).find((x) => x.n);
  // "Six eggs, actually make it a dozen" has to be understood first.
  const mended = /\b(?:no|nope|sorry|actually|i mean|not|instead|rather|wait|except|without)\b/i.test(to?.c.text ?? '');
  const loose = !!to && st().mode !== 'device' && (mended || st().mode !== 'device' && (kindOf(to.n!.kind, to.n!.body) === 'table' && !fills(to.n!.body ?? '', to.c.text)));
  const there = loose ? null : st().oneStep(() => st().addTo(said, quiet ? null : here?.id));
  if (there) {
    const change = st().change;
    st().set({ touched: { id: there, text: said, at: Date.now() } });
    return done(quiet ? change : `Added to ${st().notes.find((n) => n.id === there)?.title}`, { target: there, changed: true });
  }
  if (!quiet && here && here.kind !== 'poem') {
    const looks = isWritten(here) ? (formatCommand(here.body ?? '', said, st().notes.map((n) => n.title)) ? st().say(here.id, said) : null) : st().formatList(here.id, said);
    if (looks) { st().nameSoon(here.id); return done(looks, { target: here.id, changed: !!st().change }); }
  }
  // "Remove the last two" is counted here, and "call this rent" is a name. Neither is left to a guess.
  const some = here && !isWritten(here) ? counted(said, here.list.items.map((i) => i.name)) : null, name = here && !some ? givenName(said) : null;
  if (some || name) {
    const o = settleOn([some ?? { do: 'rename_note', title: name! }], said);
    if (o) return o;
  }
  const cmd = parseAppCommand(said);
  if (cmd && (cmd.cmd === 'shelves' || cmd.cmd === 'newShelf' || cmd.cmd === 'shelve' || (cmd.cmd === 'open' && / (?:shelf|case)$/.test(cmd.name)))) {
    const was = st().shelves, r = st().oneStep(() => st().perform(cmd));
    st().set({ change: '' });
    return done(r.note, { ok: r.ok, moved: true, changed: st().shelves !== was });
  }
  return null;
}

/**
 * Asks the cloud brain about one phrase and does what it answers. Null means the app's own rules should take it:
 * speech is set to stay on this phone, the phrase is long talk, or the cloud did not answer.
 */
export async function think(said: string, still: () => boolean, quiet = false): Promise<Outcome | null> {
  const s = useStore.getState(), here = openOne();
  if (s.mode === 'device' || !needsBrain(said, here && { kind: here.kind ?? 'list' })) return null;
  let acts: Act[];
  try { acts = (await cloudBrain(describeScreen(seen()), said)).acts; } catch { return null; }
  if (!still()) return { ok: false, note: '', changed: false, moved: false, empty: true };
  // Another page was opened while waiting: it is still about the note that was open when it was said.
  if (here && openOne()?.id !== here.id) {
    if (!useStore.getState().notes.some((n) => n.id === here.id)) return null;
    acts = acts.map((a) => (a.note || ['open', 'go', 'find', 'new_note', 'new_stack', 'rename_stack', 'delete_stack', 'undo', 'ask', 'nothing'].includes(a.do) ? a : { ...a, note: here.title }));
  }
  return settleOn(acts, said, quiet);
}

/** What becomes of an answer. Words said into a written note never disappear: when there is nothing to do with them, they are written down. */
export function settleOn(acts: Act[], said: string, quiet = false): Outcome | null {
  const here = openOne(), n = said.trim().split(/\s+/).length;
  const only = acts.length === 1 ? acts[0].do : '';
  if (!acts.length) return null;
  if (here && isWritten(here) && (only === 'nothing' || (only === 'ask' && n > 5))) acts = [{ do: 'write', text: said }];
  // A thought that is not for the app is still a thought.
  else if (!here && only === 'nothing' && n >= 8) return null;
  const was = useStore.getState().notes, stacks = useStore.getState().folders;
  let out = carryOut(acts, said, quiet);
  if (!out.ok && !out.ask && here && isWritten(here) && !out.empty) out = carryOut([{ do: 'write', text: said }], said, quiet);
  // Saying what is already so changes nothing, and leaves nothing to take back.
  const same = (n: Note) => { const o = was.find((x) => x.id === n.id); return !!o && (o === n || JSON.stringify({ ...o, updatedAt: 0 }) === JSON.stringify({ ...n, updatedAt: 0 })); };
  const now = useStore.getState();
  out.changed = out.ok && (now.notes.length !== was.length || !now.notes.every(same) || now.folders !== stacks) && !acts.every((a) => a.do === 'undo');
  if (out.ok && !out.changed && acts.length === 1) out.note = ({ add: 'Already on the list', tick: 'Already ticked', untick: 'It was not ticked' } as Record<string, string>)[acts[0].do] ?? out.note;
  if (out.empty && !out.note && !out.ask) out.note = 'Nothing to change';
  // A note that was simply made is there to see. Everything else says what it did, with Undo beside it.
  const plain = acts.length === 1 && acts[0].do === 'new_note';
  useStore.getState().set({ saidLast: { text: said, at: Date.now() }, change: out.changed && !out.ask && !plain ? out.note : '' });
  void logSaid(said, acts, out.ask ?? out.note);
  return out;
}
