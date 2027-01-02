jest.mock('expo-file-system/legacy', () => ({ documentDirectory: '/', writeAsStringAsync: async () => {}, readAsStringAsync: async () => '', getInfoAsync: async () => ({ exists: false }) }));
jest.mock('../../engine/llm', () => ({ titleOnPhone: async () => '', askModel: async () => ({ ops: [] }) }));
jest.mock('../../engine/cloud', () => ({ cloudTable: async () => ({ columns: [], rows: [] }), cloudTitle: async () => '', cloudBrain: jest.fn() }));

import { atOnce, settleOn, think } from '../../engine/think';
import { cloudBrain } from '../../engine/cloud';
import { useStore, type Note } from '../../store';

const st = () => useStore.getState();
const make = (title: string, folder: string, p: Partial<Note> & { items?: string[] } = {}): Note => ({ id: title, title, folder, pinned: false, named: 'me', updatedAt: Date.now() - 1000, kind: 'list', body: '', list: { title, grouped: false, items: (p.items ?? []).map((name, i) => ({ id: title + i, name, checked: false })) }, ...p });
const names = (id: string) => st().notes.find((n) => n.id === id)!.list.items.map((i) => i.name);
const body = (id: string) => st().notes.find((n) => n.id === id)!.body;
const at = (id?: string) => st().set({ path: id ? [{ name: 'note', id }] : [] });

beforeEach(() => {
  jest.useFakeTimers();
  st().deleteAll();
  st().set({ mode: 'cloud', change: '', prefs: { ...st().prefs, place: 'Inbox' }, folders: ['Inbox', 'Lists', 'Work'], shelves: [], notes: [
    make('Grocery list', 'Lists', { items: ['Milk', 'Eggs', 'Bread'] }), make('House', 'Inbox', { kind: 'text', body: 'The rent goes up.' }),
    make('Call with Ade', 'Work', { kind: 'text', body: 'He wants twelve.' }), make('Call with Tunde', 'Work', { kind: 'text', body: 'Half upfront.' }),
    make('TTG notes', 'Work', { kind: 'text', body: '| Song | Time | Heard |\n| tv off | 2:10 | The beat flips |' }),
  ] });
});
afterEach(() => jest.useRealTimers());

test('several things at once go back in one step', () => {
  at('Grocery list');
  const o = settleOn([{ do: 'remove', items: ['Milk'] }, { do: 'add', items: ['2 tins of tomatoes'] }, { do: 'new_stack', name: 'gym' }], 'x')!;
  expect(o.ok && o.changed).toBe(true);
  expect(names('Grocery list')).toEqual(['Eggs', 'Bread', 'Tomatoes']);
  expect(st().notes[0].list.items[2].qty).toBe('2 tins');
  expect(st().folderList().map((f) => f.name)).toContain('Gym');
  expect(st().undo('Grocery list')).toBe(true);
  expect(names('Grocery list')).toEqual(['Milk', 'Eggs', 'Bread']);
  expect(st().folderList().map((f) => f.name)).not.toContain('Gym');
});

test('a deleted note comes back, with the page it was on', () => {
  at('House');
  settleOn([{ do: 'delete_note' }], 'delete this note');
  expect(st().notes.some((n) => n.id === 'House')).toBe(false);
  expect(st().path).toEqual([]);
  expect(st().change).toBe('Deleted House');
  st().undo('');
  expect(body('House')).toBe('The rent goes up.');
  expect(st().path).toEqual([{ name: 'note', id: 'House' }]);
});

test('a deleted stack comes back with its notes and nothing else changes', () => {
  at();
  settleOn([{ do: 'delete_stack', stack: 'Work' }], 'delete the work stack');
  expect(st().notes).toHaveLength(2);
  st().toggleItem('Grocery list', 'Grocery list0');
  st().undo('');
  expect(st().notes).toHaveLength(5);
  expect(st().folders).toContain('Work');
  expect(st().notes.find((n) => n.id === 'Grocery list')!.list.items[0].checked).toBe(true);
});

test('a change made by hand afterwards is taken back first', () => {
  at('Grocery list');
  settleOn([{ do: 'add', items: ['rice'] }], 'add rice');
  st().toggleItem('Grocery list', 'Grocery list0');
  st().undo('Grocery list');
  expect(st().notes[0].list.items[0].checked).toBe(false);
  expect(names('Grocery list')).toContain('Rice');
  st().undo('Grocery list');
  expect(names('Grocery list')).not.toContain('Rice');
  expect(st().undo('Grocery list')).toBe(false);
});

test('undo in one note leaves an old change in another alone', () => {
  at('Grocery list'); settleOn([{ do: 'clear' }], 'clear the list');
  jest.setSystemTime(Date.now() + 5 * 60_000);
  at('House');
  expect(st().undo('House')).toBe(false);
  expect(names('Grocery list')).toEqual([]);
  expect(st().undo('Grocery list')).toBe(true);
  expect(names('Grocery list')).toHaveLength(3);
});

test('words said into a written note are never lost', () => {
  at('House');
  settleOn([{ do: 'nothing' }], 'the instructions said open the box');
  expect(body('House')).toBe('The rent goes up. The instructions said open the box.');
  settleOn([{ do: 'ask', question: 'Delete the note?' }], 'delete his number and move on, she said');
  expect(body('House')).toContain('Delete his number and move on, she said.');
  settleOn([{ do: 'tick', items: ['nothing like this'] }], 'tick tock goes the clock');
  expect(body('House')).toContain('Tick tock goes the clock.');
  settleOn([{ do: 'write', text: 'He wants red' }], 'so he wants red');
  expect(body('House')).toContain('So he wants red.');
  settleOn([{ do: 'write', note: 'a name that is not a note', text: 'Half before they start' }], 'half before they start');
  expect(body('House')).toContain('Half before they start.');
  expect(st().notes).toHaveLength(5);
});

test('a question changes nothing', () => {
  at();
  const o = settleOn([{ do: 'ask', question: 'Ade or Tunde?' }], 'delete the call')!;
  expect(o.ask).toBe('Ade or Tunde?');
  expect(st().notes).toHaveLength(5);
  expect(st().change).toBe('');
});

test('taking something away needs a name that fits one note only', () => {
  at();
  expect(settleOn([{ do: 'delete_note', note: 'Call' }], 'delete the call')!.ok).toBe(false);
  expect(st().notes).toHaveLength(5);
  expect(settleOn([{ do: 'open', note: 'the call with ade' }], 'open the call with ade')!.ok).toBe(true);
  expect(st().path).toEqual([{ name: 'note', id: 'Call with Ade' }]);
});

test('rows, in and out of a table', () => {
  at('House');
  settleOn([{ do: 'row', note: 'TTG notes', cells: ['hey now', '1:11', 'the pause'] }], 'x');
  expect(body('TTG notes')).toMatch(/\| hey now \| 1:11 \| The pause \|$/);
  settleOn([{ do: 'delete_row', note: 'TTG notes', which: '1' }], 'x');
  expect(body('TTG notes')).toBe('| Song | Time | Heard |\n| hey now | 1:11 | The pause |');
  settleOn([{ do: 'new_note', kind: 'table', title: 'scores', columns: ['team', 'score'] }], 'x');
  expect(st().notes.find((n) => n.title === 'Scores')!.body).toBe('| Team | Score |');
});

test('something for a note that is not there starts it', () => {
  at();
  const o = settleOn([{ do: 'add', note: 'Expenses', items: ['Spent five dollars'] }], 'x', true)!;
  const n = st().notes.find((x) => x.title === 'Expenses')!;
  expect([n.kind, n.folder, o.made, o.target]).toEqual(['list', 'Inbox', true, n.id]);
  expect(st().path).toEqual([]);
});

test('what needs no cloud', () => {
  at('Grocery list');
  expect(atOnce('Remove the last two.')!.ok).toBe(true);
  expect(names('Grocery list')).toEqual(['Milk']);
  expect(atOnce('undo')!.ok).toBe(true);
  expect(names('Grocery list')).toEqual(['Milk', 'Eggs', 'Bread']);
  expect(atOnce('In my TTG notes, add hey now. One minute eleven. The pause.')!.target).toBe('TTG notes');
  expect(atOnce('in my TTG notes add that on Euphoria he switches the flow')).toBeNull();
  expect(atOnce('add six eggs, actually make it a dozen, to the grocery list', true)).toBeNull();
  expect(atOnce('we are out of butter')).toBeNull();
  expect(atOnce('call this weekly shop')!.changed).toBe(true);
  expect(st().notes.find((n) => n.id === 'Grocery list')!.title).toBe('Weekly shop');
  expect(st().undo('Grocery list')).toBe(true);
  expect(st().notes.find((n) => n.id === 'Grocery list')!.title).toBe('Grocery list');
  expect(atOnce('Go home')!.moved).toBe(true);
  expect(st().path).toEqual([]);
});

test('no answer, or speech kept on the phone: the app\'s own rules take it', async () => {
  const ask = cloudBrain as jest.Mock;
  at('Grocery list');
  ask.mockRejectedValueOnce(new Error('No connection to the cloud'));
  expect(await think('we are out of butter', () => true)).toBeNull();
  ask.mockResolvedValueOnce({ acts: [{ do: 'add', items: ['butter'] }], ms: 1 });
  expect((await think('we are out of butter', () => true))!.note).toBe('Added butter');
  expect(ask.mock.calls[1][0]).toContain('OPEN NOTE (list\n1. [ ] Milk');
  // Cancelled while waiting: nothing is done.
  ask.mockResolvedValueOnce({ acts: [{ do: 'clear' }], ms: 1 });
  await think('clear it', () => false);
  expect(names('Grocery list')).toHaveLength(4);
  st().set({ mode: 'device' });
  ask.mockClear();
  expect(await think('we are out of butter', () => true)).toBeNull();
  expect(ask).not.toHaveBeenCalled();
});
