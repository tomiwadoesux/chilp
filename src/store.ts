import { create } from 'zustand';
import * as FS from 'expo-file-system/legacy';
import { applyOps, emptyList, newId } from './core/ops';
import { pointersFor, route } from './core/router';
import { aboutLooks, bare, formatCommand, goOn, parseAddTo, plainBody, refineTable, touch, wordsOf, type Change } from './core/format';
import { cleanTitle, quickTitle } from './core/title';
import { cloudTable, cloudTitle } from './engine/cloud';
import { titleOnPhone } from './engine/llm';
import { parseAppCommand, resolveName, type AppCommand } from './core/appcmd';
import type { ListState, Op, Timing } from './core/types';
import type { Turn } from './engine/pipeline';
import { DEMO_FOLDERS, DEMO_NOTES } from './demo';
import { withMonths, withoutMonths } from './months';

export type Phase = 'idle' | 'listening' | 'transcribing' | 'thinking';
/** A note is a checklist, plain text, or a poem. Text keeps paragraphs and a poem keeps its lines, both in `body`. */
export type Kind = 'list' | 'text' | 'poem';
export type Note = { id: string; title: string; folder: string; list: ListState; updatedAt: number; pinned: boolean; kind?: Kind; body?: string;
  /** Who gave it its title. One the person chose is never changed. `sized`: how many words it had when it was named. */
  named?: 'me' | 'auto'; sized?: number };
/** A home for stacks, one level above them. */
export type Shelf = { name: string; stacks: string[] };
/** Where on the screen something was when it was tapped, so its page can grow out of it. */
export type Spot = { x: number; y: number; w: number; h: number };
export type Route = { name: 'note'; id: string; from?: Spot } | { name: 'folder'; folder: string; from?: Spot } | { name: 'folders' } | { name: 'recent' } | { name: 'search' } | { name: 'shelves' } | { name: 'shelf'; shelf: string };
export type View2 = 'grid' | 'list';
/** Where the band sits on a folder's stack, in points from the top of the 160pt drawing. */
export const BAND_POS = [56, 76, 96, 116, 128] as const;
/** Where speech and language run: on Xchilp's cloud, or on the phone after the download. */
export type Mode = 'cloud' | 'device';
export type Download = { state: 'none' | 'downloading' | 'loading' | 'ready' | 'error'; pct: number; error?: string };

/** What is chosen in Settings. */
export type Prefs = { talk: 'both' | 'hold' | 'tap'; place: string; sorted: boolean; size: number;
  /** Small taps in the hand: when recording starts, when something is written, when an item is ticked. */
  buzz: boolean; written: boolean; tick: boolean };
const PREFS: Prefs = { talk: 'both', place: '', sorted: false, size: 1, buzz: true, written: true, tick: false };

type Saved = { shelves?: Shelf[]; prefs?: Prefs; notes: Note[]; folders: string[]; mode: Mode | null; onboarded: boolean; bands?: Record<string, number>; made?: Record<string, number>; folderView?: View2; recentView?: View2 };

type Store = Saved & {
  shelves: Shelf[];
  newShelfOpen: boolean;
  /** Choosing the shelf for some stacks, or the stacks for a shelf. */
  shelving: { stacks: string[] } | { shelf: string } | null;
  addShelf: (name: string) => string;
  deleteShelf: (name: string) => void;
  /** Puts stacks on a shelf. A stack stands on one shelf at a time. */
  shelve: (stacks: string[], shelf: string) => void;
  unshelve: (stack: string) => void;
  /** Notes whose title is being thought of. */
  naming: string[];
  /** Gives a note a short title from what is in it, unless the person has given it one. */
  autoTitle: (id: string) => Promise<void>;
  setTitle: (id: string, title: string) => void;
  /** Something said for a note that is not on screen: "in my TTG notes, add…". The note it went to, or null. */
  addTo: (said: string, except?: string | null) => string | null;
  /** The note somebody means by its name, when the name is really a note's. */
  meant: (name: string, except?: string | null) => Note | null;
  /** A list that is given a heading, a table or bold words becomes a written note. What happened, or null when it was only list talk. */
  formatList: (noteId: string, said: string) => string | null;
  /** Names a note once it has been left alone for a moment. */
  nameSoon: (id: string) => void;
  /** The last thing said, and the last thing added, ticked or written, so that "it" and "and eggs" mean something. */
  saidLast: { text: string; at: number } | null;
  touched: { id: string; items?: string[]; row?: boolean; text?: string; at: number } | null;
  /** Words that go on from where a written note ends, exactly as they are. */
  jot: (id: string, text: string) => void;
  /** A written note, laid out anew. `did` says what happened. */
  reshape: (id: string, body: string, did: string) => void;
  /** Changes to a list. What was done, or why not. */
  work: (id: string, ops: Op[]) => { ok: boolean; note: string };
  edit: (id: string, f: (n: Note) => Note) => void;
  /** The white of the New note button hands over to this note. */
  showNote: (id: string) => void;
  /** Everything one spoken request changes is one step, and goes back in one step. */
  oneStep: <T>(f: () => T) => T;
  /** A tap on a tick or a heading inside a written note. */
  touchBody: (id: string, at: number) => void;
  prefs: Prefs;
  setPref: (p: Partial<Prefs>) => void;
  /** Settings, which comes in from the left over Home. */
  settingsOpen: boolean;
  /** What just changed in the open note, in a few words, for the pill beside the mic. Empty when there is nothing to undo. */
  change: string;
  /** Talking to Search: the words go to it, and never into a note. */
  asking: boolean;
  asked: string[];
  /** The stack whose picture is on its way between Home and its own page. */
  flying: string;
  pinSelected: (on: boolean) => void;
  moveSelected: (folder: string) => void;
  moveNote: (id: string, folder: string) => void;
  hydrated: boolean;
  path: Route[];
  phase: Phase;
  transcript: string;
  lastTiming: Timing | null;
  lastNote: string;
  error: string;
  tick: number;
  searchQuery: string;
  sttLoaded: boolean;
  llmLoaded: boolean;
  download: Download;
  histories: Record<string, ListState[]>;
  bodies: Record<string, string[]>;
  bands: Record<string, number>;
  /** When each folder was made, so a new empty folder shows first. */
  made: Record<string, number>;
  folderView: View2;
  recentView: View2;
  newFolderOpen: boolean;
  /** Choosing a stack to move notes to. */
  moving: boolean;
  /** The New note button: at rest, open into mic and pen, listening, asking Search something, or handing over to the next page. */
  compose: 'idle' | 'open' | 'hear' | 'ask' | 'solid';
  /** Finished phrases said into a new note, before it is written. */
  spoken: string[];
  /** A title said into the New note button ("the title of this note is poems"), for the note that is coming. */
  spokenTitle: string | null;
  /** The phrase still being said, as far as it has been read back. */
  live: string;
  /** The next note to open should come up with the keyboard. */
  wantsKeyboard: boolean;
  /** The note just made by the New note button. Its lines rise into place once, and it is dropped if left empty. */
  freshId: string;
  /** A name to start the New folder sheet with. Only the screenshot launches set it. */
  newFolderName: string;
  editing: boolean;
  selected: string[];

  hydrate: () => Promise<void>;
  set: (p: Partial<Store>) => void;
  push: (r: Route) => void;
  pop: () => void;
  home: () => void;
  currentNoteId: () => string | null;
  currentFolder: () => string | null;
  folderList: () => { name: string; count: number; latest: number }[];
  bandOf: (name: string) => number;
  toggleSelected: (id: string) => void;
  deleteSelected: () => void;
  deleteFolders: (names: string[]) => void;
  renameFolder: (from: string, to: string) => boolean;
  say: (noteId: string, said: string) => string;
  /** Words given as if spoken, from the Yes button. The voice provider fills this in. */
  tell: (text: string) => void;
  /** "Stop too?" was just asked, after a lone leaving word was written into a poem or a text. */
  stopOffered: boolean;
  typed: (noteId: string, line: string) => void;
  settle: () => void;
  /** What was said into the New note button becomes a note; `open` also turns to it. */
  keepSpoken: (open: boolean) => string;
  /** Done asking: the answers come up under the white. `keys`: with the keyboard, and nothing asked yet. */
  answer: (asked: string, keys?: boolean) => void;
  pen: () => void;
  seedDemo: () => void;
  /** Seven months of made-up notes next to the person's own, and out again. */
  fillMonths: () => void;
  clearMonths: () => void;
  /** Notes in every format, as on boards 29, 29c and 29d. For films only. */
  seedFormats: () => void;
  addFolder: (name: string, band?: number) => void;
  addNote: (folder: string, title?: string, kind?: Kind) => Note;
  togglePin: (id: string) => boolean;
  deleteNote: (id: string) => void;
  deleteAll: () => void;
  setGrouped: (id: string, on: boolean) => void;
  toggleItem: (noteId: string, itemId: string) => void;
  undo: (id: string) => boolean;
  commit: (noteId: string, turn: Turn, history: ListState[]) => void;
  perform: (c: AppCommand) => { ok: boolean; note: string };
};

const file = () => `${FS.documentDirectory}xchilp.json`;
const oldFile = () => `${FS.documentDirectory}list.json`;

/** All that a spoken request can change. */
const KEEP = ['notes', 'folders', 'shelves', 'bands', 'made', 'histories', 'bodies', 'path'] as const;
type Snap = Pick<Store, (typeof KEEP)[number]>;

export const useStore = create<Store>((set, get) => {
  const snap = (): Snap => Object.fromEntries(KEEP.map((k) => [k, get()[k]])) as Snap;
  /** What each spoken request changed: how it was before, and just after. */
  const steps: { before: Snap; after: Snap; at: number }[] = [];
  /** True when the last spoken request is what Undo means here: it changed this note or was only just said, and nothing was changed by hand since. */
  const stepIsLast = (id: string | null): boolean => {
    const s = steps[steps.length - 1];
    if (!s) return false;
    const same = <T,>(a: T[] = [], b: T[] = []) => a.length === b.length && a[a.length - 1] === b[b.length - 1];
    const hit = !!id && s.before.notes.find((n) => n.id === id) !== s.after.notes.find((n) => n.id === id);
    if (!hit && Date.now() - s.at > 2 * 60_000) return false;
    return !id || (same(get().histories[id], s.after.histories[id]) && same(get().bodies[id], s.after.bodies[id]));
  };
  /** Puts back what the last spoken request changed, and leaves everything else as it is now. */
  const stepBack = () => {
    const { before, after } = steps.pop()!;
    const was = new Map(before.notes.map((n) => [n.id, n])), became = new Map(after.notes.map((n) => [n.id, n]));
    const gone = before.notes.filter((n) => !became.has(n.id)), made = new Set(after.notes.filter((n) => !was.has(n.id)).map((n) => n.id));
    const hit = new Set([...before.notes.filter((n) => became.get(n.id) !== n).map((n) => n.id), ...made]);
    const notes = [...get().notes.filter((n) => !made.has(n.id)).map((n) => (hit.has(n.id) ? was.get(n.id)! : n)), ...gone.filter((n) => !get().notes.some((x) => x.id === n.id))];
    const back = <T,>(now: Record<string, T[]>, old: Record<string, T[]>) => Object.fromEntries([...Object.entries(now).filter(([k]) => !hit.has(k)), ...[...hit].filter((k) => old[k]).map((k) => [k, old[k]] as const)]);
    const renamed = before.folders !== after.folders;
    const folders = renamed ? [...before.folders, ...get().folders.filter((f) => !after.folders.includes(f) && !before.folders.includes(f))] : get().folders;
    const has = (r: Route) => (r.name === 'note' ? notes.some((n) => n.id === r.id) : r.name === 'folder' ? folders.includes(r.folder) || notes.some((n) => n.folder === r.folder) : true);
    const lost = before.path.some((r) => !after.path.includes(r) && ((r.name === 'note' && gone.some((n) => n.id === r.id)) || (r.name === 'folder' && !after.folders.includes(r.folder))));
    set({ notes, folders, histories: back(get().histories, before.histories), bodies: back(get().bodies, before.bodies), touched: null,
      ...(before.shelves !== after.shelves ? { shelves: before.shelves } : {}), ...(renamed ? { bands: { ...get().bands, ...before.bands }, made: { ...get().made, ...before.made } } : {}),
      path: lost ? before.path : get().path.every(has) ? get().path : before.path.every(has) ? before.path : [] });
    persist();
  };
  const persist = () => {
    const { notes, folders, mode, onboarded, bands, made, folderView, recentView, prefs, shelves } = get();
    FS.writeAsStringAsync(file(), JSON.stringify({ notes, folders, mode, onboarded, bands, made, folderView, recentView, prefs, shelves } satisfies Saved)).catch(() => {});
  };
  const patchNote = (id: string, f: (n: Note) => Note) => {
    set({ notes: get().notes.map((n) => (n.id === id ? f(n) : n)) });
    persist();
  };
  const pushHistory = (id: string, list: ListState) => {
    const h = [...(get().histories[id] ?? []), list].slice(-50);
    set({ histories: { ...get().histories, [id]: h } });
  };

  /** A change to a written note, which can be undone. When a table came from simple rules, a model may set it out better a moment later. */
  const change = (id: string, c: Change) => {
    const n = get().notes.find((x) => x.id === id);
    if (!n) return;
    if (c.body !== (n.body ?? '')) {
      set({ bodies: { ...get().bodies, [id]: [...(get().bodies[id] ?? []), n.body ?? ''].slice(-50) } });
      patchNote(id, (x) => ({ ...x, body: c.body, updatedAt: Date.now() }));
    }
    set({ change: c.note });
    if (!c.ask || get().mode === 'device') return;
    const { columns, lines, rows } = c.ask;
    void cloudTable(columns, lines).then((t) => {
      // Only if nothing has been said since.
      if (get().notes.find((x) => x.id === id)?.body !== c.body) return;
      const better = refineTable(c.body, t.columns, t.rows, rows);
      if (better && better !== c.body) patchNote(id, (x) => ({ ...x, body: better }));
    }).catch(() => { /* the simple way stands */ });
  };

  /** The white turns to paper, then the note is simply there on it, so nothing slides or flashes. */
  const handOver = (id: string) => {
    set({ compose: 'solid', freshId: id });
    setTimeout(() => {
      set({ path: [...get().path, { name: 'note', id }], editing: false, selected: [] });
      setTimeout(() => set({ compose: 'idle' }), 400);
    }, 300);
  };

  /** What a list was before it was given a format, so that can be taken back. */
  const wasList: Record<string, { list: ListState; body: string }> = {};
  /** Names a note once it has been left alone for a moment. */
  const waits: Record<string, ReturnType<typeof setTimeout>> = {};
  const later = (id: string, ms: number) => { clearTimeout(waits[id]); waits[id] = setTimeout(() => { delete waits[id]; void get().autoTitle(id); }, ms); };

  return {
    shelves: [],
    newShelfOpen: false,
    shelving: null,
    addShelf: (name) => {
      const n = cap1(name.trim());
      const old = get().shelves.find((s) => s.name.toLowerCase() === n.toLowerCase());
      if (!n || old) return old?.name ?? '';
      set({ shelves: [{ name: n, stacks: [] }, ...get().shelves] });
      persist();
      return n;
    },
    deleteShelf: (name) => { set({ shelves: get().shelves.filter((s) => s.name !== name) }); persist(); },
    shelve: (stacks, shelf) => {
      set({ shelves: get().shelves.map((s) => ({ ...s, stacks: s.name === shelf ? [...s.stacks, ...stacks.filter((x) => !s.stacks.includes(x))] : s.stacks.filter((x) => !stacks.includes(x)) })), selected: [], editing: false });
      persist();
    },
    unshelve: (stack) => { set({ shelves: get().shelves.map((s) => ({ ...s, stacks: s.stacks.filter((x) => x !== stack) })) }); persist(); },

    naming: [],
    setTitle: (id, title) => {
      const t = title.trim();
      if (t) patchNote(id, (n) => ({ ...n, title: t, named: 'me', list: { ...n.list, title: t } }));
    },
    autoTitle: async (id) => {
      const n = get().notes.find((x) => x.id === id);
      if (!n || n.named === 'me' || get().naming.includes(id)) return;
      // A note from before titles were made: only one that still has no name of its own.
      if (!n.named && !/^New (?:list|note|poem)$/.test(n.title)) return;
      const lines = linesOf(n), sized = lines.join(' ').split(/\s+/).filter(Boolean).length;
      if (!sized || (n.named === 'auto' && sized < (n.sized ?? 0) * 2 + ((n.sized ?? 0) < 6 ? 2 : 12))) return;
      set({ naming: [...get().naming, id] });
      const items = isWritten(n) ? [] : n.list.items.map((i) => i.name);
      let title = '';
      try {
        const text = items.length ? items.join(', ') : plainBody(n.body ?? '');
        title = cleanTitle(await (get().mode === 'device' && get().llmLoaded ? titleOnPhone(text) : get().mode === 'device' ? Promise.resolve('') : cloudTitle(text)));
      } catch { /* no connection: how the note begins will do */ }
      if (!title || /^(?:new |voice )?(?:note|list|poem)$/i.test(title)) title = quickTitle(items, lines);
      set({ naming: get().naming.filter((x) => x !== id) });
      const now = get().notes.find((x) => x.id === id);
      // They may have named it themselves in the meantime.
      if (!now || now.named === 'me' || now.title !== n.title || !title) return;
      patchNote(id, (x) => ({ ...x, title, named: 'auto', sized, list: { ...x.list, title } }));
    },
    nameSoon: (id) => later(id, 1500),
    saidLast: null,
    touched: null,
    jot: (id, text) => {
      const n = get().notes.find((x) => x.id === id), t = text.trim();
      if (!n || !t) return;
      const body = n.body ?? '';
      change(id, n.kind === 'poem' ? { body: body && !body.endsWith('\n\n') ? body + '\n' + t : body + t, note: `Added “${t}”` } : goOn(body, t));
    },
    reshape: (id, body, did) => change(id, { body, note: did }),
    work: (id, ops) => {
      const n = get().notes.find((x) => x.id === id);
      if (!n) return { ok: false, note: '' };
      const r = applyOps(n.list, ops, get().histories[id] ?? []);
      if (!r.applied.length) return { ok: false, note: r.rejected.map((x) => x.reason).join('; ') };
      const note = told(r.applied);
      set({ histories: { ...get().histories, [id]: r.history.slice(-50) }, change: note });
      patchNote(id, (x) => ({ ...x, list: r.state, updatedAt: Date.now() }));
      return { ok: true, note };
    },
    edit: patchNote,
    showNote: handOver,
    oneStep: (f) => {
      const before = snap();
      const out = f();
      const after = snap();
      if (before.notes !== after.notes || before.folders !== after.folders || before.shelves !== after.shelves) { steps.push({ before, after, at: Date.now() }); if (steps.length > 20) steps.shift(); }
      return out;
    },
    formatList: (noteId, said) => {
      const n = get().notes.find((x) => x.id === noteId);
      if (!n || isWritten(n) || (!aboutLooks(said) && route(said, pointersFor(n.list.items)))) return null;
      const body = n.list.items.map((i) => `[${i.checked ? 'x' : ' '}] ${i.name}${i.qty ? ` (${i.qty})` : ''}`).join('\n');
      const c = formatCommand(body, said, get().notes.filter((x) => x.id !== noteId).map((x) => x.title));
      if (!c || c.body === body) return null;
      wasList[noteId] = { list: n.list, body: c.body };
      patchNote(noteId, (x) => ({ ...x, kind: 'text', body }));
      change(noteId, c);
      return c.note;
    },
    touchBody: (id, at) => {
      const n = get().notes.find((x) => x.id === id);
      const r = touch(n?.body ?? '', at);
      if (r) change(id, { ...r });
    },
    meant: (name, except) => {
      const key = name.toLowerCase().replace(/^(?:the|my) /, '').trim();
      if (/^(?:it|this|that|the|list|note|notes|shopping|top|bottom|end)$/.test(key)) return null;
      const all = [...get().notes].filter((n) => n.id !== except).sort((a, b) => b.updatedAt - a.updatedAt);
      const plain = (t: string) => t.toLowerCase().replace(/[^\p{L}\p{N} ]/gu, '').replace(/\s+/g, ' ').trim();
      const q = plain(key), short = q.replace(/ (?:notes?|list)$/, '');
      return all.find((x) => plain(x.title) === q) ?? all.find((x) => plain(x.title) === short || plain(x.title).replace(/ (?:notes?|list)$/, '') === short) ?? null;
    },
    addTo: (said, except) => {
      for (const c of parseAddTo(said)) {
        const n = get().meant(c.name, except);
        if (!n) continue;
        if (isWritten(n)) get().say(n.id, c.text);
        else get().work(n.id, route('add ' + c.text, pointersFor(n.list.items)) ?? [{ op: 'add', items: [{ name: c.text.replace(/[.!?]+$/, '') }] }]);
        return n.id;
      }
      return null;
    },
    prefs: PREFS,
    setPref: (p) => { set({ prefs: { ...get().prefs, ...p } }); persist(); },
    settingsOpen: false,
    change: '',
    asking: false,
    asked: [],
    flying: '',
    pinSelected: (on) => {
      const sel = new Set(get().selected);
      // Home holds three pins.
      let room = 3 - get().notes.filter((n) => n.pinned).length;
      set({ notes: get().notes.map((n) => (!sel.has(n.id) || n.pinned === on || (on && room-- <= 0) ? n : { ...n, pinned: on })), selected: [], editing: false });
      persist();
    },
    moveSelected: (folder) => {
      const sel = new Set(get().selected);
      set({ notes: get().notes.map((n) => (sel.has(n.id) ? { ...n, folder } : n)), selected: [], editing: false });
      persist();
    },
    moveNote: (id, folder) => { patchNote(id, (n) => ({ ...n, folder })); set({ lastNote: `Moved to ${folder}`, change: '' }); },
    notes: [],
    folders: ['Inbox'],
    mode: null,
    onboarded: false,
    hydrated: false,
    path: [],
    phase: 'idle',
    transcript: '',
    lastTiming: null,
    lastNote: '',
    error: '',
    tick: 0,
    searchQuery: '',
    sttLoaded: false,
    llmLoaded: false,
    download: { state: 'none', pct: 0 },
    histories: {},
    bodies: {},
    bands: {},
    made: {},
    folderView: 'grid',
    recentView: 'grid',
    newFolderOpen: false,
    moving: false,
    compose: 'idle',
    spoken: [], spokenTitle: null,
    live: '',
    wantsKeyboard: false,
    freshId: '',
    newFolderName: '',
    editing: false,
    selected: [],

    hydrate: async () => {
      try {
        const info = await FS.getInfoAsync(file());
        if (info.exists) {
          const s = JSON.parse(await FS.readAsStringAsync(file())) as Partial<Saved>;
          set({ notes: s.notes ?? [], folders: s.folders?.length ? s.folders : ['Inbox'], mode: s.mode ?? null, onboarded: !!s.onboarded, bands: s.bands ?? {}, made: s.made ?? {}, folderView: s.folderView ?? 'grid', recentView: s.recentView ?? 'grid', prefs: { ...PREFS, ...(s.prefs ?? {}) }, shelves: s.shelves ?? [] });
        } else {
          // One list from the first proof app becomes the first note.
          const old = await FS.getInfoAsync(oldFile());
          if (old.exists) {
            const list = JSON.parse(await FS.readAsStringAsync(oldFile())) as ListState;
            if (list?.items?.length) set({ notes: [{ id: newId(), title: list.title || 'Grocery list', folder: 'Lists', list, updatedAt: Date.now(), pinned: false }] });
          }
        }
      } catch { /* start fresh */ }
      // A new phone starts full: seven months of example notes, which Settings can take away again.
      if (!get().notes.length && !(await FS.getInfoAsync(file())).exists) { get().fillMonths(); }
      set({ hydrated: true });
    },

    set: (p) => {
      set(p);
      if ('mode' in p || 'onboarded' in p || 'folderView' in p || 'recentView' in p) persist();
    },
    // What was said on the last page stays there.
    push: (r) => set({ path: [...get().path, r], editing: false, selected: [], change: '', lastNote: '', transcript: '' }),
    pop: () => {
      const top = get().path[get().path.length - 1];
      set({ path: get().path.slice(0, -1), editing: false, selected: [] });
      if (top?.name === 'note') later(top.id, 300);
      // Leaving a note that was just made and never written in leaves nothing behind.
      if (top?.name === 'note' && top.id === get().freshId) {
        set({ freshId: '' });
        if (get().phase !== 'idle') return;
        const n = get().notes.find((x) => x.id === top.id);
        // The page is still sliding away, so the note goes a moment later.
        if (n && !n.list.items.length && !n.body) setTimeout(() => { set({ notes: get().notes.filter((x) => x.id !== n.id) }); persist(); }, 400);
      }
    },
    home: () => set({ path: [], editing: false, selected: [] }),

    currentNoteId: () => {
      const top = get().path[get().path.length - 1];
      return top?.name === 'note' ? top.id : null;
    },
    currentFolder: () => {
      const top = get().path[get().path.length - 1];
      if (top?.name === 'folder') return top.folder;
      if (top?.name === 'note') return get().notes.find((n) => n.id === top.id)?.folder ?? null;
      return null;
    },

    /** Every folder, newest first by its most recently changed note. */
    folderList: () => {
      const count = new Map<string, number>();
      const latest = new Map<string, number>();
      for (const f of get().folders) { count.set(f, 0); latest.set(f, get().made[f] ?? 0); }
      for (const n of get().notes) {
        if (!n.folder) continue;
        count.set(n.folder, (count.get(n.folder) ?? 0) + 1);
        latest.set(n.folder, Math.max(latest.get(n.folder) ?? 0, n.updatedAt));
      }
      return [...count.keys()]
        .sort((a, b) => (latest.get(b)! - latest.get(a)!) || a.localeCompare(b))
        .map((name) => ({ name, count: count.get(name)!, latest: latest.get(name)! }));
    },

    /** The band position chosen at random when the folder was made. Older folders get a steady one from their name. */
    bandOf: (name) => {
      const b = get().bands[name];
      if (b !== undefined) return BAND_POS[b % BAND_POS.length];
      let h = 0;
      for (const ch of name) h = (h * 31 + ch.charCodeAt(0)) >>> 0;
      return BAND_POS[h % BAND_POS.length];
    },

    toggleSelected: (id) => {
      const sel = get().selected;
      set({ selected: sel.includes(id) ? sel.filter((x) => x !== id) : [...sel, id] });
    },
    deleteSelected: () => {
      const sel = new Set(get().selected);
      set({ notes: get().notes.filter((n) => !sel.has(n.id)), selected: [], editing: false });
      persist();
    },
    /** Removes folders and every note inside them. */
    deleteFolders: (names) => {
      const gone = new Set(names);
      const keep = get().folders.filter((f) => !gone.has(f));
      set({ notes: get().notes.filter((n) => !gone.has(n.folder)), folders: keep.length ? keep : ['Inbox'], shelves: get().shelves.map((s) => ({ ...s, stacks: s.stacks.filter((x) => !gone.has(x)) })), selected: [], editing: false });
      persist();
    },
    renameFolder: (from, to) => {
      const name = to.trim();
      if (!name || name === from) return false;
      if (get().folderList().some((f) => f.name.toLowerCase() === name.toLowerCase())) return false;
      const move = <T,>(r: Record<string, T>) => { const o = { ...r }; if (from in o) { o[name] = o[from]; delete o[from]; } return o; };
      set({ notes: get().notes.map((n) => (n.folder === from ? { ...n, folder: name } : n)), folders: get().folders.map((f) => (f === from ? name : f)), bands: move(get().bands), made: move(get().made), shelves: get().shelves.map((s) => ({ ...s, stacks: s.stacks.map((x) => (x === from ? name : x)) })), selected: [], editing: false });
      persist();
      return true;
    },
    /** What was said goes straight into a text note or a poem, or changes how it looks: "new heading, food", "put these in a table". */
    tell: () => {},
    stopOffered: false,
    say: (noteId, said) => {
      const n = get().notes.find((x) => x.id === noteId);
      if (!n) return '';
      const body = n.body ?? '', t = said.trim(), poem = n.kind === 'poem';
      const lower = t.toLowerCase().replace(/[.!?,]+$/, '');
      if (/^(?:undo(?: that| it)?|take (?:that|it) back|bring (?:it|that) back)$/.test(lower)) return get().undo(noteId) ? 'Undone' : '';
      let c: Change;
      if (/^(?:new|next) (?:paragraph|verse|stanza)$/.test(lower)) c = { body: body ? body.replace(/\n+$/, '') + '\n\n' : body, note: poem ? 'New verse' : 'New paragraph' };
      else if (/^(?:delete|remove|scratch) (?:that|the last (?:line|sentence|one))$/.test(lower)) {
        const all = body.replace(/\s+$/, '').split('\n'), last = all.pop() ?? '';
        const parts = poem || /^(?:\| |#|> |` |\s*(?:\* |- |1\. |\[))/.test(last) ? [] : last.split(/(?<=[.!?])\s+/).slice(0, -1);
        c = { body: [...all, ...(parts.length ? [parts.join(' ')] : [])].join('\n').replace(/\s+$/, ''), note: 'Removed the last line' };
      } else if (poem) c = { body: body && !body.endsWith('\n\n') ? body + '\n' + t : body + t, note: `Added “${t}”` };
      else c = formatCommand(body, t, get().notes.filter((x) => x.id !== noteId).map((x) => x.title)) ?? goOn(body, t);
      change(noteId, c);
      return c.note;
    },

    /** A typed line goes into the note as it is. Only clear list commands ("tick milk") are carried out. */
    typed: (noteId, line) => {
      const t = line.trim();
      const n = get().notes.find((x) => x.id === noteId);
      if (!t || !n) return;
      if (isWritten(n)) { get().say(noteId, t); set({ tick: get().tick + 1 }); return; }
      const ops = route(t, pointersFor(n.list.items)) ?? route('add ' + t) ?? [{ op: 'add' as const, items: [{ name: t }] }];
      const r = applyOps(n.list, ops, get().histories[noteId] ?? []);
      set({ histories: { ...get().histories, [noteId]: r.history.slice(-50) }, tick: get().tick + 1, change: told(r.applied) });
      patchNote(noteId, (x) => ({ ...x, list: r.state, updatedAt: Date.now() }));
    },

    /** Done talking into the New note button: the words become a note, or Home comes back when there were none. */
    settle: () => {
      const said = get().spoken.map((x) => x.trim()).filter(Boolean);
      set({ spoken: [], live: '' });
      if (!said.length && !get().spokenTitle) { set({ compose: 'idle' }); return; }
      set({ transcript: '' });
      const whole = said.join(' ');
      // "Open lists", "new poem": the button also takes orders. A title is kept for the note, below.
      const cmd = parseAppCommand(whole);
      if (cmd && cmd.cmd !== 'renameNote') {
        const out = get().perform(cmd);
        set({ transcript: whole, lastNote: out.note, lastTiming: null, tick: get().tick + 1, compose: 'idle' });
        return;
      }
      // "In my TTG notes, add…": it goes there, and that note opens to show it.
      const there = get().addTo(whole);
      if (there) { const c = get().change; handOver(there); setTimeout(() => set({ change: c }), 320); return; }
      set({ spoken: said });
      get().keepSpoken(true);
    },

    keepSpoken: (open) => {
      let said = get().spoken.map((x) => x.trim()).filter(Boolean);
      // A title said along the way names the note and is not written into it. One called "poems" is a poem.
      let title = get().spokenTitle;
      set({ spoken: [], spokenTitle: null });
      said = said.filter((p) => { const c = parseAppCommand(p); if (c && c.cmd === 'renameNote') { title = c.title; return false; } return true; });
      const poem = !!title && /poem/i.test(title);
      // Things to get or do become a list. Anything else is kept word for word as a text note.
      let list = emptyList('New list');
      let hist: ListState[] = [];
      let isList = !poem;
      for (const p of said) {
        if (!isList) break;
        const ops = formatCommand('', p) ? null : route(p, pointersFor(list.items));
        if (!ops) { isList = false; break; }
        const r = applyOps(list, ops, hist);
        list = r.state; hist = r.history;
      }
      isList = isList && list.items.length > 0;
      const n = get().addNote(get().currentFolder() ?? get().prefs.place, title ?? undefined, isList ? 'list' : poem ? 'poem' : 'text');
      if (isList) {
        set({ histories: { ...get().histories, [n.id]: hist } });
        patchNote(n.id, (x) => ({ ...x, list: { ...list, grouped: x.list.grouped } }));
      } else for (const p of said) get().say(n.id, p);
      set({ change: '' });
      if (open) handOver(n.id);
      // The title comes a moment after the note is there, unless it was given.
      if (!title) later(n.id, 700);
      return n.id;
    },

    answer: (asked, keys) => {
      const here = get().path[get().path.length - 1]?.name === 'search';
      if (!asked && !keys) { set({ compose: 'idle' }); return; }
      set({ searchQuery: asked, wantsKeyboard: !!keys });
      // Asked again from the answers: the white goes back into the button and the new ones are there.
      if (here) { set({ compose: 'idle' }); return; }
      set({ compose: 'solid' });
      setTimeout(() => {
        set({ path: [...get().path, { name: 'search' }], editing: false, selected: [] });
        setTimeout(() => set({ compose: 'idle' }), 400);
      }, 300);
    },

    /** The pen: the same new note, with the keyboard up. */
    pen: () => {
      if (get().compose !== 'open') return;
      const n = get().addNote(get().currentFolder() ?? get().prefs.place);
      set({ wantsKeyboard: true });
      handOver(n.id);
    },

    /** Sample notes that match the design boards, for screenshots and first looks. */
    seedDemo: () => {
      const now = Date.now();
      const d0 = new Date(); d0.setHours(12, 0, 0, 0);
      const notes: Note[] = DEMO_NOTES.map((d) => ({
        id: newId(), title: d.title, folder: d.folder, pinned: d.pinned, kind: d.kind, body: d.body,
        updatedAt: d.days === 0 ? now - (4 - d.order) * 60000 : d0.getTime() - d.days * 86400000 + d.order * 60000,
        list: { title: d.title, grouped: false, items: d.items.map(([name, checked]) => ({ id: newId(), name, checked })) },
      }));
      set({ notes, folders: DEMO_FOLDERS.map(([f]) => f), bands: Object.fromEntries(DEMO_FOLDERS), made: {}, onboarded: true, mode: get().mode ?? 'cloud', histories: {}, bodies: {}, path: [], editing: false, selected: [] });
      persist();
    },

    fillMonths: () => { const s = get(); set(withMonths(s)); persist(); },
    clearMonths: () => { const s = get(); steps.length = 0; set({ ...withoutMonths(s, s.prefs.place), touched: null }); persist(); },

    seedFormats: () => {
      const make = (title: string, folder: string, body: string): Note => ({ id: newId(), title, folder, pinned: false, kind: 'text', body, named: 'me', updatedAt: Date.now(), list: emptyList(title) });
      const all = [
        make('Sunday service', 'Journal', 'The farmer ==waits for the rain== and does not pull the seed up to look at it.\n\n# What stayed with me\nWaiting is **work** you cannot see, and *nobody claps for it.*\n> Sit still long enough to hear the thing you asked for.\n\n## For this week\nCall Mum ~~Tuesday~~ Wednesday\nBring the __blue folder__\nThe rest is in [[Rain on the roof]]\n` hall wifi: grace-2026'),
        make('Album night', 'Journal', '# Bring\n[x] Speaker and the long cable\n[ ] Two chairs from upstairs\n[ ] Ice, two bags\n\n# Running order\n1. Everyone picks one song\n1. Food at the slow part\n1. Play the whole album\n\n# Food\n* Chin chin\n* Drinks\n  - Zobo, no sugar\n  - Water\n\n#~ Old set list\nOne\nTwo\nThree'),
        make('TTG notes', 'Journal', 'Things Kendrick does with his voice, and where the beat turns.\n\n| Song | Time | What I heard |\n| tv off | 2:10 | The beat flips into a new song |\n| reincarnated | 0:42 | Voice goes rough, like an old record |\n| peekaboo | 1:05 | Says it twice, second one quieter |'),
      ].filter((n) => !get().notes.some((x) => x.title === n.title));
      if (all.length) { set({ notes: [...get().notes, ...all] }); persist(); }
    },

    addFolder: (name, band) => {
      const n = name.trim();
      if (!n || get().folderList().some((f) => f.name.toLowerCase() === n.toLowerCase())) return;
      set({ folders: [...get().folders, n], bands: { ...get().bands, [n]: band ?? Math.floor(Math.random() * BAND_POS.length) }, made: { ...get().made, [n]: Date.now() } });
      persist();
    },

    addNote: (folder, title, kind = 'list') => {
      const named = title ? ('me' as const) : undefined;
      title = title ?? (kind === 'poem' ? 'New poem' : kind === 'text' ? 'New note' : 'New list');
      const note: Note = { id: newId(), title, folder, list: { ...emptyList(title), grouped: kind === 'list' && get().prefs.sorted }, updatedAt: Date.now(), pinned: false, kind, body: '', named };
      set({ notes: [...get().notes, note] });
      persist();
      return note;
    },

    togglePin: (id) => {
      const n = get().notes.find((x) => x.id === id);
      if (!n) return false;
      if (!n.pinned && get().notes.filter((x) => x.pinned).length >= 3) return false;
      patchNote(id, (x) => ({ ...x, pinned: !x.pinned }));
      return true;
    },

    deleteNote: (id) => {
      set({ notes: get().notes.filter((n) => n.id !== id), path: get().path.filter((r) => !(r.name === 'note' && r.id === id)) });
      persist();
    },
    deleteAll: () => { steps.length = 0; set({ notes: [], histories: {}, path: [], touched: null, saidLast: null }); persist(); },

    setGrouped: (id, on) => patchNote(id, (n) => ({ ...n, list: { ...n.list, grouped: on } })),

    toggleItem: (noteId, itemId) => {
      const n = get().notes.find((x) => x.id === noteId);
      if (!n) return;
      pushHistory(noteId, n.list);
      const it = n.list.items.find((i) => i.id === itemId);
      if (it) set({ change: `${it.checked ? 'Unticked' : 'Ticked'} ${it.name}`, transcript: '', lastNote: '' });
      patchNote(noteId, (x) => ({ ...x, updatedAt: Date.now(), list: { ...x.list, items: x.list.items.map((i) => (i.id === itemId ? { ...i, checked: !i.checked } : i)) } }));
    },

    undo: (id) => {
      set({ change: '', transcript: '', lastNote: '' });
      if (stepIsLast(id || null)) { stepBack(); return true; }
      const cur = get().notes.find((n) => n.id === id);
      if (cur && wasList[id] && cur.body === wasList[id].body) {
        const { list } = wasList[id];
        delete wasList[id];
        set({ bodies: { ...get().bodies, [id]: [] } });
        patchNote(id, (n) => ({ ...n, kind: 'list', body: '', list }));
        return true;
      }
      if (cur && isWritten(cur)) {
        const b = get().bodies[id] ?? [];
        if (!b.length) return false;
        set({ bodies: { ...get().bodies, [id]: b.slice(0, -1) } });
        patchNote(id, (n) => ({ ...n, body: b[b.length - 1] }));
        return true;
      }
      const h = get().histories[id] ?? [];
      const prev = h[h.length - 1];
      if (!prev) return false;
      set({ histories: { ...get().histories, [id]: h.slice(0, -1) } });
      patchNote(id, (n) => ({ ...n, list: prev }));
      return true;
    },

    commit: (noteId, turn, history) => {
      const note = turn.result.rejected.length
        ? turn.result.rejected.map((r) => r.reason).join('; ')
        : turn.ops.some((o) => o.op === 'noop')
          ? (turn.ops.find((o) => o.op === 'noop') as any).reason ?? 'Nothing to change'
          : '';
      set({ histories: { ...get().histories, [noteId]: history.slice(-50) }, lastTiming: turn.timing, lastNote: note, change: told(turn.result.applied) });
      later(noteId, 1500);
      patchNote(noteId, (n) => ({ ...n, list: turn.result.state, updatedAt: Date.now() }));
    },

    /** Carry out a spoken app command. */
    perform: (c) => {
      const s = get();
      const folderNames = s.folderList().map((f) => f.name);
      const needNote = (): Note | null => s.notes.find((n) => n.id === s.currentNoteId()) ?? null;
      switch (c.cmd) {
        case 'home': set({ path: [] }); return { ok: true, note: 'Home' };
        case 'back': set({ path: s.path.slice(0, -1) }); return { ok: true, note: 'Back' };
        case 'recent': set({ path: [{ name: 'recent' }] }); return { ok: true, note: 'Recent notes' };
        case 'open': {
          const f = resolveName(c.name, folderNames);
          if (f) { set({ path: [{ name: 'folder', folder: f }] }); return { ok: true, note: `Opened ${f}` }; }
          const shelf = resolveName(c.name.replace(/ (?:shelf|case)$/, ''), s.shelves.map((x) => x.name));
          if (shelf && (/ (?:shelf|case)$/.test(c.name) || !resolveName(c.name, s.notes.map((n) => n.title)))) { set({ path: [{ name: 'shelf', shelf }] }); return { ok: true, note: `Opened ${shelf}` }; }
          const newest = [...s.notes].sort((a, b) => b.updatedAt - a.updatedAt);
          const t = resolveName(c.name, newest.map((n) => n.title));
          const n = newest.find((x) => x.title === t);
          if (n) { set({ path: [{ name: 'note', id: n.id }] }); return { ok: true, note: `Opened ${n.title}` }; }
          return { ok: false, note: `Nothing called “${c.name}”` };
        }
        case 'newFolder': {
          s.addFolder(c.name);
          const f = resolveName(c.name, get().folderList().map((x) => x.name)) ?? c.name;
          set({ path: [{ name: 'folder', folder: f }] });
          return { ok: true, note: `Made the stack ${f}` };
        }
        case 'newList': {
          let target = s.currentFolder() ?? get().prefs.place;
          if (c.folder) {
            const f = resolveName(c.folder, folderNames);
            if (f) target = f; else { s.addFolder(c.folder); target = c.folder; }
          }
          const n = s.addNote(target, c.title, c.kind ?? 'list');
          set({ path: [...get().path.filter((r) => r.name !== 'note'), { name: 'note', id: n.id }] });
          return { ok: true, note: `New ${c.kind === 'poem' ? 'poem' : c.kind === 'text' ? 'note' : 'list'}${target ? ` in ${target}` : ''}` };
        }
        case 'pin':
        case 'unpin': {
          const n = needNote();
          if (!n) return { ok: false, note: 'Open a note first' };
          const want = c.cmd === 'pin';
          if (n.pinned === want) return { ok: true, note: want ? 'Already pinned' : 'Not pinned' };
          return s.togglePin(n.id) ? { ok: true, note: want ? 'Pinned' : 'Unpinned' } : { ok: false, note: 'Three notes are pinned already' };
        }
        case 'move': {
          const n = needNote();
          if (!n) return { ok: false, note: 'Open a note first' };
          const target = resolveName(c.folder, folderNames) ?? c.folder;
          s.addFolder(target);
          patchNote(n.id, (x) => ({ ...x, folder: target, updatedAt: Date.now() }));
          return { ok: true, note: `Moved to ${target}` };
        }
        case 'renameNote': {
          const n = needNote();
          if (!n) return { ok: false, note: 'Open a note first' };
          get().setTitle(n.id, c.title);
          return { ok: true, note: `Renamed to ${c.title}` };
        }
        case 'shelves': set({ path: [{ name: 'shelves' }] }); return { ok: true, note: 'Cases' };
        case 'newShelf': { const n = s.addShelf(c.name); set({ path: [{ name: 'shelf', shelf: n }] }); return { ok: true, note: `Made the case ${n}` }; }
        case 'shelve': {
          const stack = c.stack ? resolveName(c.stack, folderNames) : s.currentFolder();
          if (!stack) return { ok: false, note: c.stack ? `No stack called “${c.stack}”` : 'Open a stack first' };
          const shelf = resolveName(c.shelf, s.shelves.map((x) => x.name)) ?? s.addShelf(c.shelf);
          get().shelve([stack], shelf);
          return { ok: true, note: `${stack} is in ${shelf}` };
        }
        case 'search': {
          const top = s.path[s.path.length - 1];
          set({ searchQuery: c.query, path: top?.name === 'search' ? s.path : [...s.path, { name: 'search' }] });
          return { ok: true, note: `Searching for “${c.query}”` };
        }
      }
    },
  };
});

/** One change to a list, said back in a few words. */
function told(ops: Op[]): string {
  const few = (n: string[]) => (n.length <= 2 ? n.join(' and ') : `${n[0]}, ${n[1]} and ${n.length - 2} more`);
  let out = '';
  for (const o of ops) {
    if (o.op === 'add') out = `Added ${few(o.items.map((i) => i.name))}`;
    else if (o.op === 'check') out = `Ticked ${few(o.items)}`;
    else if (o.op === 'uncheck') out = `Unticked ${few(o.items)}`;
    else if (o.op === 'remove') out = `Removed ${few(o.items)}`;
    else if (o.op === 'rename') out = `Changed ${o.from} to ${o.to}`;
    else if (o.op === 'move') out = `Moved ${o.item} to the ${o.to}`;
    else if (o.op === 'regroup') out = o.by === 'section' ? 'Sorted the list' : 'Back in spoken order';
    else if (o.op === 'clear') out = 'Cleared the list';
    else if (o.op === 'undo') out = '';
  }
  return out;
}

/** Small helpers shared by screens. */
const cap1 = (t: string) => (t ? t[0].toUpperCase() + t.slice(1) : t);
export const isWritten = (n: Note) => n.kind === 'text' || n.kind === 'poem';
export const doneCount = (n: Note) => n.list.items.filter((i) => i.checked).length;
/** A text note's paragraphs, or a poem's lines (an empty string marks the gap between verses). */
/** On a small page a tick is drawn as a tick. */
export const paragraphs = (n: Note) => plainBody(n.body ?? '').split('\n').map((p) => p.trim().replace(/^\[x\] /, '✓ ').replace(/^\[ \] /, '○ ')).filter(Boolean);
export const poemLines = (n: Note) => (n.body ?? '').replace(/\n{3,}/g, '\n\n').split('\n').map((l) => l.trim());
/** The lines to show for any kind of note: on a stack's front page, in previews, in search. */
export const linesOf = (n: Note): string[] => n.kind === 'poem' ? poemLines(n).filter(Boolean).map(bare) : n.kind === 'text' ? wordsOf(n.body ?? '').flatMap((p) => p.split(/(?<=[.!?])\s+/)) : n.list.items.map((i) => i.name);
export const preview = (n: Note) => {
  if (n.kind === 'poem') { const l = poemLines(n).filter(Boolean); return l.length ? l.slice(0, 2).join(' / ') : 'Empty'; }
  if (n.kind === 'text') return paragraphs(n).join(' ') || 'Empty';
  return n.list.items.length ? n.list.items.slice(0, 6).map((i) => i.name).join(', ') : 'Empty';
};
export const wordCount = (n: Note) => wordsOf(n.body ?? '').join(' ').split(/\s+/).filter(Boolean).length;
export const plainText = (n: Note) => isWritten(n) ? `${n.title}\n${plainBody(n.body ?? '')}` : `${n.title}\n${n.list.items.map((i) => `${i.checked ? '[x]' : '[ ]'} ${i.name}${i.qty ? ` (${i.qty})` : ''}`).join('\n')}`;

export function shortWhen(ms: number): string {
  const d = new Date(ms);
  const day = (x: Date) => new Date(x.getFullYear(), x.getMonth(), x.getDate()).getTime();
  const days = Math.round((day(new Date()) - day(d)) / 86400000);
  if (days <= 0) return 'Today';
  if (days === 1) return 'Yesterday';
  if (days <= 4) return ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'][d.getDay()];
  return `${['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][d.getMonth()]} ${d.getDate()}`;
}

/** Three things that would work on the screen in view, for the reply pill after a while of quiet. Always real names. */
export function hintsFor(s: { path: Route[]; notes: Note[]; folders: string[] }): string[] {
  const top = s.path[s.path.length - 1];
  const newest = [...s.notes].sort((a, b) => b.updatedAt - a.updatedAt);
  const lastWord = (t?: string) => (t ?? 'the deposit').split(' ').pop()!.toLowerCase();
  if (top?.name === 'note') {
    const n = s.notes.find((x) => x.id === top.id);
    if (!n) return [];
    if (n.kind !== 'list') return ['new paragraph', 'delete the last line', `call this ${(n.title.split(' ')[0] || 'rent').toLowerCase()}`];
    const open = n.list.items.find((i) => !i.checked)?.name.toLowerCase() ?? 'the first one';
    return [`tick ${open}`, 'add two more things', 'put these in a table'];
  }
  if (top?.name === 'folder') return ['new list', `open ${(newest.find((n) => n.folder === top.folder)?.title ?? 'a note').toLowerCase()}`, `move this to ${(s.folders.find((f) => f !== top.folder) ?? 'inbox').toLowerCase()}`];
  if (top?.name === 'search') return [`what did I say about ${lastWord(newest[0]?.title)}`];
  return ['add rice and beans', `what did I say about ${lastWord(newest[0]?.title)}`, `open ${(s.folders[0] ?? 'journal').toLowerCase()}`];
}
