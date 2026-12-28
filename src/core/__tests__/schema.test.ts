import { parseModelOps } from '../schema';

test('one thing may come as item or items', () => {
  expect(parseModelOps('{"ops":[{"op":"remove","item":"Milk"}]}')).toEqual([{ op: 'remove', items: ['Milk'] }]);
  expect(parseModelOps('{"ops":[{"op":"check","items":["Milk","Eggs"]}]}')).toEqual([{ op: 'check', items: ['Milk', 'Eggs'] }]);
  expect(parseModelOps('{"ops":[{"op":"move","item":"Milk","to":"bottom"}]}')).toEqual([{ op: 'move', item: 'Milk', to: 'bottom' }]);
  expect(parseModelOps('{"ops":[{"op":"remove"}]}')).toEqual([]);
});
