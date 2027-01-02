import { applyOps, emptyList, listForPrompt } from '../ops';
import { route } from '../router';
import { resolveItem, similarity } from '../fuzzy';
import { sectionFor } from '../sections';
import { parseModelOps } from '../schema';
import { TEST_SET } from '../testset';
import type { ListState, Op } from '../types';

function listOf(names: string[]): ListState {
  const s = emptyList();
  return applyOps(s, [{ op: 'add', items: names.map((name) => ({ name })) }]).state;
}

function norm(ops: Op[]): any[] {
  // compare loosely: lowercase names, ignore ids/reasons
  return ops.map((o: any) => {
    const c: any = { op: o.op };
    if (o.items) c.items = o.items.map((i: any) => (typeof i === 'string' ? i.toLowerCase() : { name: i.name.toLowerCase(), ...(i.qty ? { qty: i.qty } : {}) }));
    if (o.from) c.from = o.from.toLowerCase();
    if (o.to) c.to = typeof o.to === 'string' ? o.to.toLowerCase() : o.to;
    if (o.item) c.item = o.item.toLowerCase();
    if (o.by) c.by = o.by;
    return c;
  });
}

describe('router handles every code-marked case in the test set', () => {
  for (const c of TEST_SET.filter((t) => t.via === 'code')) {
    test(`${c.id}: "${c.say}"`, () => {
      const ops = route(c.say);
      expect(ops).not.toBeNull();
      expect(norm(ops!)).toEqual(norm(c.expect));
    });
  }
});

describe('router hands off model-marked cases instead of guessing', () => {
  for (const c of TEST_SET.filter((t) => t.via === 'model')) {
    test(`${c.id}: "${c.say}"`, () => {
      const ops = route(c.say);
      // Either null (model takes over) or exactly right. Never wrong.
      if (ops !== null) expect(norm(ops)).toEqual(norm(c.expect));
    });
  }
});

describe('every test-set expectation applies cleanly to its list', () => {
  for (const c of TEST_SET) {
    test(c.id, () => {
      const state = listOf(c.list);
      const r = applyOps(state, c.expect);
      // noop/undo on fresh history may be rejected; everything else must apply
      const nonTrivial = c.expect.filter((o) => o.op !== 'undo' && o.op !== 'noop');
      expect(r.applied.filter((o) => o.op !== 'undo' && o.op !== 'noop').length).toBe(nonTrivial.length);
    });
  }
});

describe('ops', () => {
  test('add, check, regroup keep every item', () => {
    let s = listOf(['Milk', 'Eggs', 'Bananas', 'Bread', 'Butter', 'Diet coke', 'Peanut butter']);
    s = applyOps(s, [{ op: 'add', items: [{ name: 'Coffee' }, { name: 'Greek yogurt' }] }]).state;
    s = applyOps(s, [{ op: 'check', items: ['bananas', 'bread'] }]).state;
    const before = s.items.length;
    s = applyOps(s, [{ op: 'regroup', by: 'section' }]).state;
    expect(s.items.length).toBe(before);
    expect(s.items.filter((i) => i.checked).map((i) => i.name).sort()).toEqual(['Bananas', 'Bread']);
    expect(s.items.find((i) => i.name === 'Milk')?.section).toBe('Dairy & eggs');
    expect(s.items.find((i) => i.name === 'Coffee')?.section).toBe('Beverages');
    expect(s.items.find((i) => i.name === 'Peanut butter')?.section).toBe('Pantry');
    expect(s.grouped).toBe(true);
  });

  test('duplicates are not added twice', () => {
    const s = listOf(['Milk']);
    const r = applyOps(s, [{ op: 'add', items: [{ name: 'milk' }] }]);
    expect(r.state.items.length).toBe(1);
  });

  test('unknown item is rejected, not guessed', () => {
    const s = listOf(['Milk']);
    const r = applyOps(s, [{ op: 'check', items: ['caviar'] }]);
    expect(r.applied.length).toBe(0);
    expect(r.rejected[0].reason).toMatch(/not on the list/);
  });

  test('ambiguous item is rejected with candidates', () => {
    const s = listOf(['Oat milk', 'Almond milk']);
    const r = applyOps(s, [{ op: 'check', items: ['milk'] }]);
    expect(r.applied.length).toBe(0);
    expect(r.rejected[0].reason).toMatch(/could be/);
  });

  test('undo restores the previous state', () => {
    const s = listOf(['Milk']);
    const r1 = applyOps(s, [{ op: 'remove', items: ['milk'] }]);
    expect(r1.state.items.length).toBe(0);
    const r2 = applyOps(r1.state, [{ op: 'undo' }], r1.history);
    expect(r2.state.items.map((i) => i.name)).toEqual(['Milk']);
  });

  test('prompt listing is compact', () => {
    const s = listOf(['Milk', 'Eggs']);
    expect(listForPrompt(s)).toBe('1. [ ] Milk\n2. [ ] Eggs');
  });
});

describe('fuzzy', () => {
  test('yogurt matches greek yogurt', () => {
    expect(similarity('yogurt', 'Greek yogurt')).toBeGreaterThan(0.6);
  });
  test('plural and singular match', () => {
    expect(similarity('banana', 'Bananas')).toBe(1);
  });
  test('resolve picks the single candidate', () => {
    const s = listOf(['Milk', 'Greek yogurt']);
    expect(resolveItem('yogurt', s.items).item?.name).toBe('Greek yogurt');
  });
});

describe('sections', () => {
  test.each([
    ['Milk', 'Dairy & eggs'], ['Diet coke', 'Beverages'], ['Bananas', 'Produce'], ['Agege bread', 'Bakery'],
    ['Garri', 'Pantry'], ['Titus fish', 'Meat & fish'], ['Omo detergent', 'Household'], ['Ewedu', 'Produce'],
    ['Frozen chicken', 'Frozen'], ['Laptop charger', 'Other'],
  ])('%s → %s', (name, section) => {
    expect(sectionFor(name)).toBe(section);
  });
});

describe('model output parsing', () => {
  test('parses valid ops and drops junk', () => {
    const ops = parseModelOps('{"ops":[{"op":"check","items":["Bananas","Bread"]},{"op":"fly"},{"op":"add","items":[]}]}');
    expect(ops).toEqual([{ op: 'check', items: ['Bananas', 'Bread'] }]);
  });
  test('survives text around the JSON', () => {
    const ops = parseModelOps('Sure! {"ops":[{"op":"undo"}]} done');
    expect(ops).toEqual([{ op: 'undo' }]);
  });
});

describe('pointing words', () => {
  const ctx = { last: 'Bread', lastChecked: 'Milk' };
  test.each(['delete that', 'delete this', 'bring it back', 'take that back', 'scratch that', 'undo that', 'oops', 'not that one', 'remove it'])('"%s" takes the last change back', (say) => {
    expect(route(say, ctx)).toEqual([{ op: 'undo' }]);
  });
  test.each(['tick this', 'tick that', 'check it off', 'mark that done', 'that one is done', 'done with this'])('"%s" ticks the newest open item', (say) => {
    expect(route(say, ctx)).toEqual([{ op: 'check', items: ['Bread'] }]);
  });
  test('"untick that" unticks the newest ticked item', () => {
    expect(route('untick that', ctx)).toEqual([{ op: 'uncheck', items: ['Milk'] }]);
  });
  test('"tick this" with nothing on the list is left to the model', () => {
    expect(route('tick this')).toBeNull();
  });
  test.each(['sort it', 'sort', 'sort the list', 'organise this', 'tidy it up'])('"%s" sorts', (say) => {
    expect(route(say, ctx)).toEqual([{ op: 'regroup', by: 'section' }]);
  });
  test.each(['unsort', 'put it back in order', 'original order'])('"%s" goes back to spoken order', (say) => {
    expect(route(say, ctx)).toEqual([{ op: 'regroup', by: 'none' }]);
  });
  test('real items are still removed by name', () => {
    expect(route('delete the milk', ctx)).toEqual([{ op: 'remove', items: ['milk'] }]);
  });
});

describe('app commands', () => {
  const { parseAppCommand, resolveName } = require('../appcmd');
  test.each([
    ['open the grocery list', { cmd: 'open', name: 'grocery' }],
    ['Open Lists.', { cmd: 'open', name: 'lists' }],
    ['go home', { cmd: 'home' }],
    ['go back', { cmd: 'back' }],
    ['show me recent', { cmd: 'recent' }],
    ['new folder recipes', { cmd: 'newFolder', name: 'Recipes' }],
    ['new stack recipes', { cmd: 'newFolder', name: 'Recipes' }],
    ['make a stack called work stuff', { cmd: 'newFolder', name: 'Work stuff' }],
    ['add a new stack for church', { cmd: 'newFolder', name: 'Church' }],
    ['open the journal folder', { cmd: 'open', name: 'journal' }],
    ['open the journal stack', { cmd: 'open', name: 'journal' }],
    ['put this note in the journal stack', { cmd: 'move', folder: 'Journal' }],
    ['new list called packing in the trips stack', { cmd: 'newList', title: 'Packing', folder: 'Trips' }],
    ['create a folder called work stuff', { cmd: 'newFolder', name: 'Work stuff' }],
    ['new list', { cmd: 'newList' }],
    ['new note', { cmd: 'newList', kind: 'text' }],
    ['open a new note', { cmd: 'newList', kind: 'text' }],
    ['open a new list', { cmd: 'newList' }],
    ['new poem called the walk home in poems', { cmd: 'newList', title: 'The walk home', folder: 'Poems', kind: 'poem' }],
    ['new list called packing', { cmd: 'newList', title: 'Packing' }],
    ['start a new list for the party in lists', { cmd: 'newList', title: 'The party', folder: 'Lists' }],
    ['pin this', { cmd: 'pin' }],
    ['unpin this note', { cmd: 'unpin' }],
    ['move this to lists', { cmd: 'move', folder: 'Lists' }],
    ['put this note in the journal folder', { cmd: 'move', folder: 'Journal' }],
    ['where did I say something about the landlord', { cmd: 'search', query: 'landlord' }],
    ['find plantain', { cmd: 'search', query: 'plantain' }],
    ['rename this to weekend shop', { cmd: 'renameNote', title: 'Weekend shop' }],
  ])('"%s"', (say, want) => {
    expect(parseAppCommand(say)).toEqual(want);
  });
  test.each(['move it to the top', 'milk, eggs and bread', 'tick the milk', 'delete that'])('"%s" is list talk', (say) => {
    expect(parseAppCommand(say)).toBeNull();
  });
  test('names resolve loosely', () => {
    expect(resolveName('grocery', ['Dinner for six', 'Grocery list'])).toBe('Grocery list');
    expect(resolveName('lists', ['Inbox', 'Lists'])).toBe('Lists');
    expect(resolveName('taxes', ['Inbox', 'Lists'])).toBeNull();
  });
});
