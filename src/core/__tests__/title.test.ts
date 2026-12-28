import { cleanTitle, quickTitle } from '../title';

test('a model’s answer is cut to fit', () => {
  expect(cleanTitle('"Rent and the flat."')).toBe('Rent and the flat');
  expect(cleanTitle('Title: Things to ask the landlord about the generator')).toBe('Things to ask the landlord');
  expect(cleanTitle('**Kendrick’s voice in the**')).toBe('Kendrick’s voice');
  expect(cleanTitle('\n\n')).toBe('');
  for (const t of ['One two three four five six seven', 'Extraordinarily complicated procurement negotiations continue']) { expect(cleanTitle(t).split(' ').length).toBeLessThanOrEqual(5); expect(cleanTitle(t).length).toBeLessThanOrEqual(40); }
});
test('without a model', () => {
  expect(quickTitle(['Oat milk', 'Eggs', 'Tomatoes', 'Coffee beans'], [])).toBe('Groceries');
  expect(quickTitle(['Charger', 'Passport'], [])).toBe('Charger and passport');
  expect(quickTitle(['Charger', 'Passport', 'Two shirts'], [])).toBe('Charger and 2 more');
  expect(quickTitle([], ['Okay so I need to call the supplier on Monday about the deposit.'])).toBe('Call the supplier on Monday');
  expect(quickTitle([], ['The part where he drops his voice, right before the beat turns.'])).toBe('The part where he drops');
  expect(quickTitle([], [])).toBe('');
});
