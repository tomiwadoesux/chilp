import { create } from 'zustand';
import * as FS from 'expo-file-system/legacy';
import { applyOps, emptyList, newId } from './core/ops';
import { pointersFor, route } from './core/router';
import { parseAppCommand, resolveName, type AppCommand } from './core/appcmd';
import type { ListState, Op, Timing } from './core/types';
import type { Turn } from './engine/pipeline';
import { DEMO_FOLDERS, DEMO_NOTES } from './demo';

export type Phase = 'idle' | 'listening' | 'transcribing' | 'thinking';
/** A note is a checklist, plain text, or a poem. Text keeps paragraphs and a poem keeps its lines, both in `body`. */
export type Kind = 'list' | 'text' | 'poem';
export type Note = { id: string; title: string; folder: string; list: ListState; updatedAt: number; pinned: boolean; kind?: Kind; body?: string };
/** Where on the screen something was when it was tapped, so its page can grow out of it. */
export type Spot = { x: number; y: number; w: number; h: number };
export type Route = { name: 'note'; id: string; from?: Spot } | { name: 'folder'; folder: string; from?: Spot } | { name: 'folders' } | { name: 'recent' } | { name: 'search' };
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
const PREFS: Prefs = { talk: 'both', place: 'Inbox', sorted: false, size: 1, buzz: true, written: true, tick: false };

type Saved = { prefs?: Prefs; notes: Note[]; folders: string[]; mode: Mode | null; onboarded: boolean; bands?: Record<string, number>; made?: Record<string, number>; folderView?: View2; recentView?: View2 };

type Store = Saved & {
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
  typed: (noteId: string, line: string) => void;
  settle: () => void;
  /** Done asking: the answers come up under the white. `keys`: with the keyboard, and nothing asked yet. */
  answer: (asked: string, keys?: boolean) => void;
  pen: () => void;
  seedDemo: () => void;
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

export const useStore = create<Store>((set, get) => {
  const persist = () => {
    const { notes, folders, mode, onboarded, bands, made, folderView, recentView, prefs } = get();
    FS.writeAsStringAsync(file(), JSON.stringify({ notes, folders, mode, onboarded, bands, made, folderView, recentView, prefs } satisfies Saved)).catch(() => {});
  };
  const patchNote = (id: string, f: (n: Note) => Note) => {
    set({ notes: get().notes.map((n) => (n.id === id ? f(n) : n)) });
    persist();
  };
  const pushHistory = (id: string, list: ListState) => {
    const h = [...(get().histories[id] ?? []), list].slice(-50);
    set({ histories: { ...get().histories, [id]: h } });
  };

  /** The white turns to paper, then the note is simply there on it, so nothing slides or flashes. */
  const handOver = (id: string) => {
    set({ compose: 'solid', freshId: id });
    setTimeout(() => {
      set({ path: [...get().path, { name: 'note', id }], editing: false, selected: [] });
      setTimeout(() => set({ compose: 'idle' }), 400);
    }, 300);
  };

  return {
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
    spoken: [],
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
          set({ notes: s.notes ?? [], folders: s.folders?.length ? s.folders : ['Inbox'], mode: s.mode ?? null, onboarded: !!s.onboarded, bands: s.bands ?? {}, made: s.made ?? {}, folderView: s.folderView ?? 'grid', recentView: s.recentView ?? 'grid', prefs: { ...PREFS, ...(s.prefs ?? {}) } });
        } else {
          // One list from the first proof app becomes the first note.
          const old = await FS.getInfoAsync(oldFile());
          if (old.exists) {
            const list = JSON.parse(await FS.readAsStringAsync(oldFile())) as ListState;
            if (list?.items?.length) set({ notes: [{ id: newId(), title: list.title || 'Grocery list', folder: 'Lists', list, updatedAt: Date.now(), pinned: false }] });
          }
        }
      } catch { /* start fresh */ }
      set({ hydrated: true });
    },

    set: (p) => {
      set(p);
      if ('mode' in p || 'onboarded' in p || 'folderView' in p || 'recentView' in p) persist();
    },
    push: (r) => set({ path: [...get().path, r], editing: false, selected: [], change: '' }),
    pop: () => {
      const top = get().path[get().path.length - 1];
      set({ path: get().path.slice(0, -1), editing: false, selected: [] });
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
      set({ notes: get().notes.filter((n) => !gone.has(n.folder)), folders: keep.length ? keep : ['Inbox'], selected: [], editing: false });
      persist();
    },
    renameFolder: (from, to) => {
      const name = to.trim();
      if (!name || name === from) return false;
      if (get().folderList().some((f) => f.name.toLowerCase() === name.toLowerCase())) return false;
      const move = <T,>(r: Record<string, T>) => { const o = { ...r }; if (from in o) { o[name] = o[from]; delete o[from]; } return o; };
      set({ notes: get().notes.map((n) => (n.folder === from ? { ...n, folder: name } : n)), folders: get().folders.map((f) => (f === from ? name : f)), bands: move(get().bands), made: move(get().made), selected: [], editing: false });
      persist();
      return true;
    },
    /** What was said goes straight into a text note or a poem: a sentence joins the paragraph, a poem gets a new line. */
    say: (noteId, said) => {
      const n = get().notes.find((x) => x.id === noteId);
      if (!n) return '';
      const body = n.body ?? '';
      const t = said.trim();
      const lower = t.toLowerCase().replace(/[.!?,]+$/, '');
      set({ bodies: { ...get().bodies, [noteId]: [...(get().bodies[noteId] ?? []), body].slice(-50) } });
      let next = body, note = '';
      if (/^(?:new|next) (?:paragraph|verse|stanza)$/.test(lower)) { next = body ? body + '\n\n' : body; note = n.kind === 'poem' ? 'New verse' : 'New paragraph'; }
      else if (/^(?:delete|remove|scratch|undo) (?:that|the last (?:line|sentence|one))$/.test(lower)) {
        const parts = n.kind === 'poem' ? body.split('\n') : body.split(/(?<=[.!?])\s+/);
        while (parts.length && !parts[parts.length - 1].trim()) parts.pop();
        parts.pop();
        next = parts.join(n.kind === 'poem' ? '\n' : ' ').replace(/\s+$/, ''); note = 'Removed the last line';
      } else if (n.kind === 'poem') { next = body && !body.endsWith('\n\n') ? body + '\n' + t : body + t; note = `Added “${t}”`; }
      else { const s2 = /[.!?]$/.test(t) ? t : t + '.'; next = !body || body.endsWith('\n\n') ? body + cap1(s2) : body + ' ' + cap1(s2); note = 'Added'; }
      patchNote(noteId, (x) => ({ ...x, body: next, updatedAt: Date.now() }));
      set({ change: note });
      return note;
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
      if (!said.length) { set({ compose: 'idle' }); return; }
      set({ transcript: '' });
      const whole = said.join(' ');
      // "Open lists", "new poem": the button also takes orders.
      const cmd = parseAppCommand(whole);
      if (cmd) {
        const out = get().perform(cmd);
        set({ transcript: whole, lastNote: out.note, lastTiming: null, tick: get().tick + 1, compose: 'idle' });
        return;
      }
      // Things to get or do become a list. Anything else is kept word for word as a text note.
      let list = emptyList('New list');
      let hist: ListState[] = [];
      let isList = true;
      for (const p of said) {
        const ops = route(p, pointersFor(list.items));
        if (!ops) { isList = false; break; }
        const r = applyOps(list, ops, hist);
        list = r.state; hist = r.history;
      }
      isList = isList && list.items.length > 0;
      const n = get().addNote(get().currentFolder() ?? get().prefs.place, undefined, isList ? 'list' : 'text');
      if (isList) {
        set({ histories: { ...get().histories, [n.id]: hist } });
        patchNote(n.id, (x) => ({ ...x, list: { ...list, grouped: x.list.grouped } }));
      } else for (const p of said) get().say(n.id, p);
      set({ change: '' });
      handOver(n.id);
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

    addFolder: (name, band) => {
      const n = name.trim();
      if (!n || get().folderList().some((f) => f.name.toLowerCase() === n.toLowerCase())) return;
      set({ folders: [...get().folders, n], bands: { ...get().bands, [n]: band ?? Math.floor(Math.random() * BAND_POS.length) }, made: { ...get().made, [n]: Date.now() } });
      persist();
    },

    addNote: (folder, title, kind = 'list') => {
      title = title ?? (kind === 'poem' ? 'New poem' : kind === 'text' ? 'New note' : 'New list');
      const note: Note = { id: newId(), title, folder, list: { ...emptyList(title), grouped: kind === 'list' && get().prefs.sorted }, updatedAt: Date.now(), pinned: false, kind, body: '' };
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
    deleteAll: () => { set({ notes: [], histories: {}, path: [] }); persist(); },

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
      const cur = get().notes.find((n) => n.id === id);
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
          return { ok: true, note: `New ${c.kind === 'poem' ? 'poem' : c.kind === 'text' ? 'note' : 'list'} in ${target}` };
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
          patchNote(n.id, (x) => ({ ...x, title: c.title, list: { ...x.list, title: c.title } }));
          return { ok: true, note: `Renamed to ${c.title}` };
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
export const paragraphs = (n: Note) => (n.body ?? '').split(/\n\s*\n/).map((p) => p.replace(/\n/g, ' ').trim()).filter(Boolean);
export const poemLines = (n: Note) => (n.body ?? '').replace(/\n{3,}/g, '\n\n').split('\n').map((l) => l.trim());
/** The lines to show for any kind of note: on a stack's front page, in previews, in search. */
export const linesOf = (n: Note): string[] => n.kind === 'poem' ? poemLines(n).filter(Boolean) : n.kind === 'text' ? paragraphs(n).flatMap((p) => p.split(/(?<=[.!?])\s+/)) : n.list.items.map((i) => i.name);
export const preview = (n: Note) => {
  if (n.kind === 'poem') { const l = poemLines(n).filter(Boolean); return l.length ? l.slice(0, 2).join(' / ') : 'Empty'; }
  if (n.kind === 'text') return paragraphs(n).join(' ') || 'Empty';
  return n.list.items.length ? n.list.items.slice(0, 6).map((i) => i.name).join(', ') : 'Empty';
};
export const wordCount = (n: Note) => (n.body ?? '').split(/\s+/).filter(Boolean).length;
export const plainText = (n: Note) => isWritten(n) ? `${n.title}\n${n.body ?? ''}` : `${n.title}\n${n.list.items.map((i) => `${i.checked ? '[x]' : '[ ]'} ${i.name}${i.qty ? ` (${i.qty})` : ''}`).join('\n')}`;

export function shortWhen(ms: number): string {
  const d = new Date(ms);
  const day = (x: Date) => new Date(x.getFullYear(), x.getMonth(), x.getDate()).getTime();
  const days = Math.round((day(new Date()) - day(d)) / 86400000);
  if (days <= 0) return 'Today';
  if (days === 1) return 'Yesterday';
  if (days <= 4) return ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'][d.getDay()];
  return `${['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][d.getMonth()]} ${d.getDate()}`;
}
