import { create } from 'zustand';
import * as FS from 'expo-file-system/legacy';
import { emptyList, newId } from './core/ops';
import { resolveName, type AppCommand } from './core/appcmd';
import type { ListState, Timing } from './core/types';
import type { Turn } from './engine/pipeline';

export type Phase = 'idle' | 'listening' | 'transcribing' | 'thinking';
export type Note = { id: string; title: string; folder: string; list: ListState; updatedAt: number; pinned: boolean };
export type Route = { name: 'note'; id: string } | { name: 'folder'; folder: string } | { name: 'folders' } | { name: 'recent' } | { name: 'search' };
export type View2 = 'grid' | 'list';
/** Where the band sits on a folder's stack, in points from the top of the 160pt drawing. */
export const BAND_POS = [56, 76, 96, 116, 128] as const;
/** Where speech and language run: on Xchilp's cloud, or on the phone after the download. */
export type Mode = 'cloud' | 'device';
export type Download = { state: 'none' | 'downloading' | 'loading' | 'ready' | 'error'; pct: number; error?: string };

type Saved = { notes: Note[]; folders: string[]; mode: Mode | null; onboarded: boolean; bands?: Record<string, number>; folderView?: View2; recentView?: View2 };

type Store = Saved & {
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
  bands: Record<string, number>;
  folderView: View2;
  recentView: View2;
  newFolderOpen: boolean;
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
  seedDemo: () => void;
  addFolder: (name: string) => void;
  addNote: (folder: string, title?: string) => Note;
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
    const { notes, folders, mode, onboarded, bands, folderView, recentView } = get();
    FS.writeAsStringAsync(file(), JSON.stringify({ notes, folders, mode, onboarded, bands, folderView, recentView } satisfies Saved)).catch(() => {});
  };
  const patchNote = (id: string, f: (n: Note) => Note) => {
    set({ notes: get().notes.map((n) => (n.id === id ? f(n) : n)) });
    persist();
  };
  const pushHistory = (id: string, list: ListState) => {
    const h = [...(get().histories[id] ?? []), list].slice(-50);
    set({ histories: { ...get().histories, [id]: h } });
  };

  return {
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
    bands: {},
    folderView: 'grid',
    recentView: 'grid',
    newFolderOpen: false,
    editing: false,
    selected: [],

    hydrate: async () => {
      try {
        const info = await FS.getInfoAsync(file());
        if (info.exists) {
          const s = JSON.parse(await FS.readAsStringAsync(file())) as Partial<Saved>;
          set({ notes: s.notes ?? [], folders: s.folders?.length ? s.folders : ['Inbox'], mode: s.mode ?? null, onboarded: !!s.onboarded, bands: s.bands ?? {}, folderView: s.folderView ?? 'grid', recentView: s.recentView ?? 'grid' });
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
    push: (r) => set({ path: [...get().path, r], editing: false, selected: [] }),
    pop: () => set({ path: get().path.slice(0, -1), editing: false, selected: [] }),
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
      for (const f of get().folders) { count.set(f, 0); latest.set(f, 0); }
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

    /** Sample notes that match the design boards, for screenshots and first looks. */
    seedDemo: () => {
      const day = 86400000, now = Date.now();
      const mk = (title: string, folder: string, daysAgo: number, items: [string, boolean?][], pinned = false): Note => ({
        id: newId(), title, folder, pinned, updatedAt: now - daysAgo * day - Math.floor(Math.random() * 1000),
        list: { title, grouped: false, items: items.map(([name, checked]) => ({ id: newId(), name, checked: !!checked })) },
      });
      const notes: Note[] = [
        mk('Grocery list', 'Lists', 0, [['Milk'], ['Eggs'], ['Bananas', true], ['Bread', true], ['Coffee'], ['Greek yogurt'], ['Plantain'], ['Charger']], true),
        mk('Dinner for six', 'Lists', 1, [['Jollof base'], ['Two chickens', true], ['Plantain'], ['Pepper mix'], ['Soft drinks'], ['Ice'], ['Paper plates']]),
        mk('Packing list', 'Lists', 5, [['Charger'], ['Passport'], ['Two shirts'], ['Toothbrush'], ['Notebook'], ['Umbrella']]),
        mk('Things to return', 'Lists', 8, [['The charger'], ['The blue folder'], ['The borrowed book']]),
        mk('Showroom follow-ups', 'Hungkee', 1.2, [['Call the Ibadan dealer about the March order', true], ['Send the new price list'], ['Book the truck for Thursday'], ['Confirm spare parts'], ['Update the client group']], true),
        mk('Price list questions', 'Hungkee', 12, [['Ask about the new model'], ['Delivery dates for January']]),
        mk('Morning pages', 'Journal', 3, [['Woke early'], ['Wrote before the house was up'], ['Quiet until seven']]),
        mk('Rain on the roof', 'Poems', 5.5, [['First two lines'], ['And a rhyme still to fix']]),
        mk('Things to sort', 'Inbox', 8.5, [['Charger'], ['The blue folder'], ['The borrowed book'], ['And the spare key']]),
        mk('Jollof base', 'Recipes', 12.5, [['Tomato'], ['Pepper'], ['Onion'], ['Thyme'], ['Stock']]),
        mk('Doorbell', 'Ideas', 24, [['A quieter doorbell for the afternoon nap']]),
        mk('Schedule', 'Work', 33, [['Draft the delivery schedule for the first week'], ['Order the display stands']]),
      ];
      const folders = ['Lists', 'Hungkee', 'Journal', 'Poems', 'Inbox', 'Recipes', 'Ideas', 'Work'];
      const order = [2, 0, 3, 1, 4, 2, 0, 3];
      set({ notes, folders, bands: Object.fromEntries(folders.map((f, i) => [f, order[i]])), onboarded: true, mode: get().mode ?? 'cloud', histories: {}, path: [], editing: false, selected: [] });
      persist();
    },

    addFolder: (name) => {
      const n = name.trim();
      if (!n || get().folderList().some((f) => f.name.toLowerCase() === n.toLowerCase())) return;
      set({ folders: [...get().folders, n], bands: { ...get().bands, [n]: Math.floor(Math.random() * BAND_POS.length) } });
      persist();
    },

    addNote: (folder, title = 'New list') => {
      const note: Note = { id: newId(), title, folder, list: emptyList(title), updatedAt: Date.now(), pinned: false };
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
      patchNote(noteId, (x) => ({ ...x, updatedAt: Date.now(), list: { ...x.list, items: x.list.items.map((i) => (i.id === itemId ? { ...i, checked: !i.checked } : i)) } }));
    },

    undo: (id) => {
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
      set({ histories: { ...get().histories, [noteId]: history.slice(-50) }, lastTiming: turn.timing, lastNote: note });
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
        case 'recent': set({ path: [{ name: 'recent' }] }); return { ok: true, note: 'Recent' };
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
          return { ok: true, note: `Made the folder ${f}` };
        }
        case 'newList': {
          let target = s.currentFolder() ?? 'Inbox';
          if (c.folder) {
            const f = resolveName(c.folder, folderNames);
            if (f) target = f; else { s.addFolder(c.folder); target = c.folder; }
          }
          const n = s.addNote(target, c.title ?? 'New list');
          set({ path: [...get().path.filter((r) => r.name !== 'note'), { name: 'note', id: n.id }] });
          return { ok: true, note: `New list in ${target}` };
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

/** Small helpers shared by screens. */
export const doneCount = (n: Note) => n.list.items.filter((i) => i.checked).length;
export const preview = (n: Note) => (n.list.items.length ? n.list.items.slice(0, 6).map((i) => i.name).join(', ') : 'Empty');

export function shortWhen(ms: number): string {
  const d = new Date(ms);
  const day = (x: Date) => new Date(x.getFullYear(), x.getMonth(), x.getDate()).getTime();
  const days = Math.round((day(new Date()) - day(d)) / 86400000);
  if (days <= 0) return 'Today';
  if (days === 1) return 'Yesterday';
  if (days < 7) return ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'][d.getDay()];
  return `${['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][d.getMonth()]} ${d.getDate()}`;
}
