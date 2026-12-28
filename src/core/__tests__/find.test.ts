import { findScore, findWords } from '../find';

test('asked out loud', () => {
  expect(findWords('What did I say about the landlord?')).toEqual(['landlord']);
  expect(findWords("Where did I put the Ibadan dealer's number")).toEqual(['ibadan', 'dealers', 'number']);
  expect(findWords('the who')).toEqual(['the', 'who']);
});

test('the note that answers', () => {
  const q = findWords('what did I say about the landlord');
  expect(findScore('Rent', ['The landlord wants the second half.'], q)).toBeGreaterThan(0);
  expect(findScore('Groceries', ['Milk', 'Eggs'], q)).toBe(0);
  expect(findScore('Landlord', [], q)).toBeGreaterThan(findScore('Rent', ['landlord'], q));
  expect(findScore('List', ['Eggs, 12'], ['egg'])).toBeGreaterThan(0);
});
