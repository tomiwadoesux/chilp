import { withMonths, withoutMonths } from '../../months';
import { emptyList } from '../ops';

const mine = (id: string, folder: string, pinned = false) => ({ id, title: id, folder, pinned, kind: 'text' as const, body: 'mine', updatedAt: 5, list: emptyList(id) });

describe('seven months of example notes', () => {
  const before = { notes: [mine('a', 'Inbox', true), mine('b', 'Gym')], folders: ['Inbox', 'Gym', 'Mine'], shelves: [{ name: 'Music', stacks: ['Mine'] }], bands: { Gym: 1 }, made: { Mine: 9 } };
  const full = withMonths(before);
  it('goes in next to what is there', () => {
    expect(full.notes.length).toBeGreaterThan(200);
    expect(full.notes.slice(0, 2)).toEqual(before.notes);
    expect(full.notes.filter((n) => n.pinned).length).toBe(3);
    expect(full.bands.Gym).toBe(1);
    expect(full.shelves.find((s) => s.name === 'Music')!.stacks).toContain('Mine');
    expect(full.notes.every((n) => n.folder === '' || full.folders.includes(n.folder))).toBe(true);
    expect(full.notes.some((n) => n.folder === '')).toBe(true);
    expect(full.notes.every((n) => n.updatedAt <= Date.now())).toBe(true);
  });
  it('goes in once', () => expect(withMonths(full)).toBe(full));
  it('comes out and leaves the rest as it was', () => expect(withoutMonths(full, 'Inbox')).toEqual(before));
});
