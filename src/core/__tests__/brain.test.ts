import { addRow, counted, describeScreen, dropRow, givenName, kindOf, needsBrain, ownWords, parseActs, plainOrder, tableBody, type SeenNote } from '../brain';

const list = (names: string[], done: string[] = []) => ({ title: '', grouped: false, items: names.map((n, i) => ({ id: String(i), name: n.split('|')[0], qty: n.split('|')[1], checked: done.includes(n) })) });
const note = (p: Partial<SeenNote>): SeenNote => ({ title: 'Grocery list', stack: 'Lists', kind: 'list', body: '', list: list([]), pinned: false, ...p });
const TABLE = 'Things he does.\n\n| Song | Time | What I heard |\n| tv off | 2:10 | The beat flips |\n| peekaboo | 1:05 | Says it twice |';

// The same words are checked in BrainTests.swift. They are what the test of the brain was run with.
test('what the brain is shown: a list', () => {
  expect(describeScreen({ screen: 'home', open: note({ list: list(['Milk', 'Eggs|12', 'Rice'], ['Rice']) }), touched: { title: 'Grocery list', items: ['Eggs'] }, said: 'add a dozen eggs', stacks: ['Inbox', 'Lists'], notes: [{ title: 'Grocery list', kind: 'list', stack: 'Lists' }, { title: 'House', kind: 'text', stack: 'Inbox' }] }))
    .toBe('SCREEN: note "Grocery list" in stack Lists\nOPEN NOTE (list\n1. [ ] Milk\n2. [ ] Eggs (12)\n3. [x] Rice)\nLAST TOUCHED: Eggs in "Grocery list"\nLAST SAID: add a dozen eggs\nSTACKS: Inbox, Lists\nNOTES, newest first: Grocery list (list, Lists); House (text, Inbox)');
});
test('what the brain is shown: a table, a text, and answers', () => {
  const base = { screen: 'home', stacks: ['Music'], notes: [] };
  expect(describeScreen({ ...base, open: note({ title: 'TTG notes', stack: 'Music', kind: 'text', body: TABLE, pinned: true }), touched: { title: 'TTG notes', row: true } }))
    .toBe('SCREEN: note "TTG notes" in stack Music, pinned\nOPEN NOTE (table, columns Song / Time / What I heard\n1. tv off | 2:10 | The beat flips\n2. peekaboo | 1:05 | Says it twice)\nLAST TOUCHED: the last row of "TTG notes"\nSTACKS: Music\nNOTES, newest first: ');
  expect(describeScreen({ ...base, open: note({ title: 'House', stack: 'Inbox', kind: 'text', body: '# Rent\nIt goes up in **May**.' }) }))
    .toBe('SCREEN: note "House" in stack Inbox\nOPEN NOTE (text\nRent\nIt goes up in May.)\nLAST TOUCHED: nothing yet\nSTACKS: Music\nNOTES, newest first: ');
  expect(describeScreen({ ...base, screen: 'search', found: ['House'] })).toBe('SCREEN: search\nLAST TOUCHED: nothing yet\nFOUND: House\nSTACKS: Music\nNOTES, newest first: ');
});
test('only the end of a long note is shown', () => {
  const s = describeScreen({ screen: 'home', open: note({ kind: 'text', body: 'word '.repeat(2000) + 'the end' }), stacks: [], notes: [] });
  expect(s.length).toBeLessThan(1700);
  expect(s).toContain('the end)');
});
test('a note that ends in a table is a table', () => {
  expect(kindOf('text', TABLE)).toBe('table');
  expect(kindOf('text', TABLE + '\nAnd more.')).toBe('text');
  expect(kindOf('poem', 'a')).toBe('poem');
});

test('answers are read strictly', () => {
  expect(parseActs({ actions: [{ do: 'tick', item: 'Milk' }, { do: 'add', items: ['eggs', 3, null, ' '] }, 'no', { nope: 1 }, { do: 'new_note', title: '<UNKNOWN>', kind: 'list', on: 'yes' }] }))
    .toEqual([{ do: 'tick', item: 'Milk', items: ['Milk'] }, { do: 'add', items: ['eggs', '3'] }, { do: 'new_note', kind: 'list' }]);
  expect(parseActs('x')).toEqual([]);
  expect(parseActs({ actions: Array(40).fill({ do: 'undo' }) })).toHaveLength(12);
});

test('the person\'s own words are kept', () => {
  expect(ownWords('so, the light comes in from the side around five', 'The light comes in from the side around five.')).toBe('so, the light comes in from the side around five');
  expect(ownWords('meet at five, no, sorry, meet at six', 'meet at six')).toBe('meet at six');
});

test('long talk is never sent', () => {
  const text = { kind: 'text' }, long = 'he shouted go back and nobody in the whole wide street moved even a little bit';
  expect(needsBrain(long, text)).toBe(false);
  expect(needsBrain(long, null)).toBe(true);
  expect(needsBrain('okay now move the part about the rent to the end of the note please and thank you', text)).toBe(true);
  expect(needsBrain('word '.repeat(80), null)).toBe(false);
  expect(needsBrain('  ', null)).toBe(false);
});
test('what is always said the same way', () => {
  expect(['Go home.', 'back', 'Okay, take that back', 'undo it please', 'undo me slowly', 'go back to the shop'].map(plainOrder)).toEqual(['home', 'back', 'undo', 'undo', null, null]);
});

test('counting is done here', () => {
  const names = ['Milk', 'Eggs', 'Bread', 'Garri', 'Rice'];
  const c = (s: string) => { const r = counted(s, names); return r && [r.do, ...r.items]; };
  expect(c('remove the last two')).toEqual(['remove', 'Garri', 'Rice']);
  expect(c('Tick the first three items.')).toEqual(['tick', 'Milk', 'Eggs', 'Bread']);
  expect(c('delete the first item on the list')).toEqual(['remove', 'Milk']);
  expect(c('remove item three')).toEqual(['remove', 'Bread']);
  expect(c('untick the second one')).toEqual(['untick', 'Eggs']);
  expect(c('cross off number 4')).toEqual(['tick', 'Garri']);
  expect(c('delete last item listed')).toEqual(['remove', 'Rice']);
  for (const s of ['remove the last nine', 'remove item twelve', 'remove the milk', 'the last two', 'remove the last supper painting']) expect(c(s)).toBeNull();
});

test('a name for the note', () => {
  expect(['Call this rent.', 'rename it to slow start', 'okay, name this note Album night', 'call it printer meeting please', 'call it a day', 'call this number tomorrow', 'call this whole thing off before anybody in the house notices', 'call Mum', 'name it and claim it', 'Call this node slow start'].map(givenName))
    .toEqual(['rent', 'slow start', 'Album night', 'printer meeting', null, null, null, null, null, 'slow start']);
});

test('rows go into the table and out of it', () => {
  expect(addRow(TABLE + '\n\nLater.', ['hey now', '1:11', 'The pause', 'before the verse'])).toBe(TABLE + '\n| hey now | 1:11 | The pause, before the verse |\n\nLater.');
  expect(addRow('only words', ['a'])).toBeNull();
  expect(dropRow(TABLE, '1')).toEqual({ body: TABLE.replace('\n| tv off | 2:10 | The beat flips |', ''), row: 'tv off' });
  expect(dropRow(TABLE, 'last')!.row).toBe('peekaboo');
  expect(dropRow(TABLE, '3')).toBeNull();
  expect(tableBody(['team', 'score'], [['Home', '2', 'late'], ['Away', '']])).toBe('| Team | Score |\n| Home | 2, late |\n| Away | · |');
});
