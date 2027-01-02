import months from './months.json';
import { emptyList } from './core/ops';
import type { Note, Shelf } from './store';

/**
 * Seven months of made-up notes (months.json, written by scripts/gen-months.py), to see the app full. They go in next to the
 * person's own notes and come out again without touching them: every one of them has an id that starts with "ex-".
 */
type Raw = { t: string; s: string; k: 'list' | 'text' | 'poem'; d: number; h: number; b?: string; i?: [string, number][]; p: boolean };
type Has = { notes: Note[]; folders: string[]; shelves: Shelf[]; bands: Record<string, number>; made: Record<string, number> };
const ALL = months as unknown as { stacks: [string, number][]; shelves: [string, string[]][]; notes: Raw[] };
const mine = (n: Note) => !n.id.startsWith('ex-');

export function withMonths(s: Has): Has {
  if (s.notes.some((n) => !mine(n))) return s;
  const now = Date.now();
  let pins = 3 - s.notes.filter((n) => n.pinned).length;
  const made: Note[] = ALL.notes.map((d, i) => {
    const day = new Date(now); day.setHours(0, 0, 0, 0); day.setDate(day.getDate() - d.d);
    return {
      id: `ex-${i}`, title: d.t, folder: d.s, kind: d.k, body: d.b ?? '', named: 'me', pinned: d.p && pins-- > 0,
      updatedAt: d.d === 0 ? now + d.h * 3600000 : day.getTime() + d.h * 3600000,
      list: { ...emptyList(d.t), items: (d.i ?? []).map(([name, on], k) => ({ id: `ex-${i}-${k}`, name, checked: !!on })) },
    };
  });
  const placed = new Set(s.shelves.flatMap((x) => x.stacks));
  const shelves = [...s.shelves];
  ALL.shelves.forEach(([name, stacks], i) => {
    const free = stacks.filter((x) => !placed.has(x)), at = shelves.findIndex((x) => x.name.toLowerCase() === name.toLowerCase());
    if (at >= 0) shelves[at] = { ...shelves[at], stacks: [...shelves[at].stacks, ...free] }; else shelves.splice(Math.min(i, shelves.length), 0, { name, stacks: free });
  });
  return {
    notes: [...s.notes, ...made],
    folders: [...s.folders, ...ALL.stacks.map(([n]) => n).filter((n) => !s.folders.includes(n))],
    bands: { ...Object.fromEntries(ALL.stacks.filter(([n]) => !s.folders.includes(n))), ...s.bands },
    made: s.made, shelves,
  };
}

/** The example notes go. A stack or a shelf stays when something of the person's own is in it. */
export function withoutMonths(s: Has, place: string): Has {
  const notes = s.notes.filter(mine);
  const empty = new Set(ALL.stacks.map(([n]) => n).filter((n) => n !== place && n !== 'Inbox' && !notes.some((x) => x.folder === n)));
  const names = new Set(ALL.shelves.map(([n]) => n));
  const keep = (r: Record<string, number>) => Object.fromEntries(Object.entries(r).filter(([k]) => !empty.has(k)));
  return {
    notes, folders: s.folders.filter((f) => !empty.has(f)), bands: keep(s.bands), made: keep(s.made),
    shelves: s.shelves.map((x) => ({ ...x, stacks: x.stacks.filter((y) => !empty.has(y)) })).filter((x) => !names.has(x.name) || x.stacks.length > 0),
  };
}
