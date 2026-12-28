import { aboutLooks, blocksOf, clock, formatCommand, goOn, parseAddTo, plainBody, refineTable, spansOf, touch } from '../format';
import { parseAppCommand } from '../appcmd';
import { route } from '../router';

/** Says one thing after another, and gives back the note. */
const talk = (start: string, ...said: string[]) => said.reduce((b, s) => (formatCommand(b, s, ['Rain on the roof', 'Call notes']) ?? goOn(b, s)).body, start);

describe('what each format is said with', () => {
  test('headings', () => {
    expect(talk('', 'New heading, food')).toBe('# Food');
    expect(talk('Hello there.', 'Smaller heading, drinks', 'zobo with no sugar')).toBe('Hello there.\n\n## Drinks\nZobo with no sugar.');
    expect(talk('', 'heading home now')).toBe('Heading home now.');
    expect(talk('What stayed with me.', 'Make that a heading')).toBe('# What stayed with me');
  });
  test('looks', () => {
    const b = 'Call Mum Tuesday, or Friday maybe. Bring the passport.';
    expect(talk(b, 'Make Friday bold')).toBe('Call Mum Tuesday, or **Friday** maybe. Bring the passport.');
    expect(talk(b, 'Italic on maybe.')).toContain('*maybe*');
    expect(talk(b, 'Underline passport')).toContain('the __passport__.');
    expect(talk(b, 'Cross out Tuesday')).toContain('~~Tuesday~~');
    expect(talk(b, 'Highlight that part')).toBe('Call Mum Tuesday, or Friday maybe. ==Bring the passport.==');
    expect(formatCommand(b, 'underline London')).toEqual({ body: b, note: '“london” is not in this note' });
    expect(talk('', 'highlight of my day was the food')).toBe('Highlight of my day was the food.');
  });
  test('quote', () => {
    expect(talk('He said this. Sit still long enough.', 'Quote that')).toBe('He said this.\n> Sit still long enough.');
    expect(talk('Sit still.', 'quote that', 'I liked it')).toBe('> Sit still.\nI liked it.');
  });
  test('lists', () => {
    expect(talk('Speaker, two chairs and ice.', 'Make these a checklist')).toBe('[ ] Speaker\n[ ] Two chairs\n[ ] Ice');
    expect(talk('Everyone picks one song. Food at the slow part.', 'Number these', 'Play the whole album')).toBe('1. Everyone picks one song\n1. Food at the slow part\n1. Play the whole album');
    expect(talk('Chin chin. Drinks.', 'Make these points', 'zobo', 'move that in', 'water')).toBe('* Chin chin\n* Drinks\n  - Zobo\n  - Water');
    expect(talk('[ ] Ice\n[ ] Chairs', 'tick the chairs')).toBe('[ ] Ice\n[x] Chairs');
  });
  test('table', () => {
    const b = 'Things he does.\n\ntv off, 2:10, the beat flips\nreincarnated, 0:42, voice goes rough, like an old record';
    const t = talk(b, 'Put these in a table. Song, time, what I heard.');
    expect(t).toBe('Things he does.\n\n| Song | Time | What I heard |\n| tv off | 2:10 | The beat flips |\n| reincarnated | 0:42 | Voice goes rough, like an old record |');
    const more = goOn(t, 'Add hey now. One minute eleven. He whispers, then the beat drops.');
    expect(more.note).toBe('Added hey now');
    expect(more.body.split('\n').pop()).toBe('| hey now | 1:11 | He whispers, then the beat drops |');
    expect(talk(t, 'turn that table back into text')).toBe('Things he does.\n\ntv off, 2:10, The beat flips\nreincarnated, 0:42, Voice goes rough, like an old record');
    // Said clearly, a row stays as it was said, whatever a model makes of it. One with a gap may be filled in.
    expect(more.ask).toBeUndefined();
    expect(refineTable(more.body, [], [['', '1:11', 'Hey now']], 1)).toBe(more.body);
    const gap = goOn(t, 'Hey now at one minute eleven he whispers.');
    expect(gap.ask?.rows).toBe(1);
    expect(refineTable(gap.body, [], [['hey now', '1:11', 'he whispers']], 1)?.split('\n').pop()).toBe('| hey now | 1:11 | He whispers |');
    expect(refineTable(more.body, [], [['hey now', '1:11']], 1)).toBeNull();
  });
  test('said to a list, some words can only be about looks', () => {
    for (const t of ['New heading, food', 'Smaller heading, drinks', 'Heading: food', 'Okay, put these in a table', 'Make them points', 'Number these']) expect([t, aboutLooks(t)]).toEqual([t, true]);
    for (const t of ['Milk, eggs and bread', 'Heading home, call mum', 'Add a table', 'Tick the milk', 'Make that two', 'Number 9 screws']) expect([t, aboutLooks(t)]).toEqual([t, false]);
  });
  test('fold', () => {
    const b = '# Food\nRice.\n\n# Old set list\nOne.\n## Part two\nTwo.\n# After\nEnd.';
    const f = formatCommand(b, 'Fold the old set list')!;
    expect(f.note).toBe('Folded Old set list');
    const shown = blocksOf(f.body);
    expect(shown.map((x) => x.k)).toEqual(['h1', 'p', 'gap', 'h1', 'h1', 'p']);
    expect(shown[3]).toMatchObject({ folded: true, hidden: 3 });
    expect(talk(f.body, 'unfold old set list')).toBe(b);
    expect(formatCommand(b, 'fold the laundry')).toBeNull();
  });
  test('links', () => { expect(talk('The rest is in.', 'link to rain on the roof')).toBe('The rest is in. [[Rain on the roof]]'); });
});

test('spans', () => {
  expect(spansOf('Waiting is **work** you *cannot* see 2 * 3')).toEqual([{ t: 'Waiting is ' }, { t: 'work', b: true }, { t: ' you ' }, { t: 'cannot', i: true }, { t: ' see 2 * 3' }]);
  expect(spansOf('==**a** b==')).toEqual([{ t: 'a', b: true, h: true }, { t: ' b', h: true }]);
});
test('numbers count on their own, and start again after a break', () => {
  expect(blocksOf('1. a\n1. b\n\n1. c').flatMap((b) => ('n' in b ? [b.n] : []))).toEqual([1, 2, 1]);
});
test('touch', () => { expect(touch('Hi.\n[ ] Ice', 1)).toEqual({ body: 'Hi.\n[x] Ice', note: 'Ticked Ice' }); expect(touch('Hi.', 0)).toBeNull(); });
test('plain text for sharing', () => { expect(plainBody('# Food\n* **Rice**\n1. a\n1. b\n> Yes\n| A | B |\n| c | d |')).toBe('Food\n• Rice\n1. a\n2. b\n“Yes”\nA, B\nc, d'); });
test('clock', () => { expect([clock('one minute eleven'), clock('2 minutes and forty two seconds'), clock('three minutes'), clock('last minute')]).toEqual(['1:11', '2:42', '3:00', 'last minute']); });
test('adding to a note by name', () => {
  expect(parseAddTo('In my TTG notes, add hey now, one minute eleven.')).toEqual([{ name: 'TTG notes', text: 'hey now, one minute eleven.' }]);
  expect(parseAddTo('add two bags of ice to my party list')).toEqual([{ name: 'party list', text: 'two bags of ice' }]);
  expect(parseAddTo('milk and eggs')).toEqual([]);
  // As it was once heard: "at" for "add", and a full stop for the pause.
  expect(parseAddTo('In my TTG notes. At hey now, minute eleven.')).toEqual([{ name: 'TTG notes', text: 'hey now, minute eleven.' }]);
  expect(parseAddTo('In my TTG notes, hey now, one minute eleven.')).toEqual([{ name: 'TTG notes', text: 'hey now, one minute eleven.' }]);
});
test('a list cut off in the middle is still a list', () => {
  expect(route('Oat milk, eggs, tomatoes, and.')).toEqual(route('Oat milk, eggs, tomatoes'));
});
test('shelves', () => {
  expect(parseAppCommand('new shelf church')).toEqual({ cmd: 'newShelf', name: 'Church' });
  expect(parseAppCommand('put this stack on the work shelf')).toEqual({ cmd: 'shelve', shelf: 'Work' });
  expect(parseAppCommand('put poems on the home shelf')).toEqual({ cmd: 'shelve', stack: 'poems', shelf: 'Home' });
  expect(parseAppCommand('show my shelves')).toEqual({ cmd: 'shelves' });
});
