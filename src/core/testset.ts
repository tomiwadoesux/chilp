import type { Op } from './types';

/**
 * The test set. Written before the app. Each case: the list as it stands,
 * what the person says, and the ops that must come out. The router handles
 * the ones marked `code`; the model must handle the rest. Cases marked
 * `model` are the real exam.
 */
export type Case = { id: string; list: string[]; say: string; expect: Op[]; via: 'code' | 'model' };

const G = ['Milk', 'Eggs', 'Bananas', 'Bread', 'Butter', 'Diet coke', 'Peanut butter'];

export const TEST_SET: Case[] = [
  // --- add ---
  { id: 'add-1', list: [], say: 'milk, eggs, bananas, bread, butter, diet coke and peanut butter', via: 'code',
    expect: [{ op: 'add', items: ['milk', 'eggs', 'bananas', 'bread', 'butter', 'diet coke', 'peanut butter'].map((name) => ({ name })) }] },
  { id: 'add-2', list: G, say: "let's add coffee and greek yogurt too", via: 'code', expect: [{ op: 'add', items: [{ name: 'coffee' }, { name: 'greek yogurt' }] }] },
  { id: 'add-3', list: G, say: 'add two cartons of milk', via: 'code', expect: [{ op: 'add', items: [{ name: 'milk', qty: '2 cartons' }] }] },
  { id: 'add-4', list: G, say: 'we need rice', via: 'code', expect: [{ op: 'add', items: [{ name: 'rice' }] }] },
  { id: 'add-5', list: G, say: 'and coffee too', via: 'code', expect: [{ op: 'add', items: [{ name: 'coffee' }] }] },
  { id: 'add-6', list: G, say: "don't forget garri", via: 'code', expect: [{ op: 'add', items: [{ name: 'garri' }] }] },
  { id: 'add-7', list: G, say: 'put a dozen eggs on the list', via: 'code', expect: [{ op: 'add', items: [{ name: 'eggs', qty: '12' }] }] },
  { id: 'add-8', list: G, say: 'add milk, no, almond milk', via: 'model', expect: [{ op: 'add', items: [{ name: 'almond milk' }] }] },
  { id: 'add-9', list: G, say: 'get me some plantain and palm oil', via: 'code', expect: [{ op: 'add', items: [{ name: 'plantain' }, { name: 'palm oil' }] }] },
  { id: 'add-10', list: G, say: 'mac and cheese', via: 'model', expect: [{ op: 'add', items: [{ name: 'mac and cheese' }] }] },

  // --- check ---
  { id: 'check-1', list: G, say: 'and then actually, I think I have bananas and bread already', via: 'code', expect: [{ op: 'check', items: ['bananas', 'bread'] }] },
  { id: 'check-2', list: G, say: 'tick bread', via: 'code', expect: [{ op: 'check', items: ['bread'] }] },
  { id: 'check-3', list: G, say: 'done with eggs', via: 'code', expect: [{ op: 'check', items: ['eggs'] }] },
  { id: 'check-4', list: G, say: 'got the milk', via: 'code', expect: [{ op: 'check', items: ['milk'] }] },
  { id: 'check-5', list: G, say: 'check off the first two', via: 'model', expect: [{ op: 'check', items: ['Milk', 'Eggs'] }] },
  { id: 'check-6', list: G, say: 'everything except peanut butter is done', via: 'model', expect: [{ op: 'check', items: ['Milk', 'Eggs', 'Bananas', 'Bread', 'Butter', 'Diet coke'] }] },
  { id: 'check-7', list: ['Milk', 'Greek yogurt'], say: 'tick yogurt', via: 'code', expect: [{ op: 'check', items: ['yogurt'] }] },
  { id: 'check-8', list: G, say: "we've got butter at home", via: 'code', expect: [{ op: 'check', items: ['butter'] }] },

  // --- uncheck / undo ---
  { id: 'uncheck-1', list: G, say: 'uncheck bread', via: 'code', expect: [{ op: 'uncheck', items: ['bread'] }] },
  { id: 'undo-1', list: G, say: 'no, put it back', via: 'code', expect: [{ op: 'undo' }] },
  { id: 'undo-2', list: G, say: 'undo that', via: 'code', expect: [{ op: 'undo' }] },

  // --- remove ---
  { id: 'remove-1', list: G, say: 'take bread off', via: 'code', expect: [{ op: 'remove', items: ['bread'] }] },
  { id: 'remove-2', list: G, say: 'remove the diet coke', via: 'code', expect: [{ op: 'remove', items: ['diet coke'] }] },
  { id: 'remove-3', list: G, say: "we don't need butter anymore", via: 'code', expect: [{ op: 'remove', items: ['butter'] }] },

  // --- edit ---
  { id: 'edit-1', list: ['Milk', 'Yogurt'], say: 'the yogurt, make it greek yogurt', via: 'model', expect: [{ op: 'rename', from: 'Yogurt', to: 'Greek yogurt' }] },
  { id: 'edit-2', list: G, say: 'change milk to oat milk', via: 'model', expect: [{ op: 'rename', from: 'Milk', to: 'Oat milk' }] },
  { id: 'edit-3', list: G, say: 'move bread to the top', via: 'model', expect: [{ op: 'move', item: 'Bread', to: 'top' }] },

  // --- regroup ---
  { id: 'group-1', list: G, say: 'great, now can you separate these by section of the grocery store', via: 'code', expect: [{ op: 'regroup', by: 'section' }] },
  { id: 'group-2', list: G, say: 'sort it by aisle', via: 'code', expect: [{ op: 'regroup', by: 'section' }] },
  { id: 'group-3', list: G, say: 'one list again, no sections', via: 'code', expect: [{ op: 'regroup', by: 'none' }] },

  // --- clear ---
  { id: 'clear-1', list: G, say: 'clear the list', via: 'code', expect: [{ op: 'clear' }] },
  { id: 'clear-2', list: G, say: 'start over', via: 'code', expect: [{ op: 'clear' }] },

  // --- multi ---
  { id: 'multi-1', list: G, say: 'add coffee and tick bread', via: 'code', expect: [{ op: 'add', items: [{ name: 'coffee' }] }, { op: 'check', items: ['bread'] }] },
  { id: 'multi-2', list: G, say: 'add coffee. then take milk off. then sort by section', via: 'code', expect: [{ op: 'add', items: [{ name: 'coffee' }] }, { op: 'remove', items: ['milk'] }, { op: 'regroup', by: 'section' }] },

  // --- not an edit ---
  { id: 'noop-1', list: G, say: 'what is on my list', via: 'model', expect: [{ op: 'noop' }] },
  { id: 'noop-2', list: G, say: 'did I add eggs', via: 'model', expect: [{ op: 'noop' }] },
  { id: 'noop-3', list: G, say: 'set a reminder for 5pm', via: 'model', expect: [{ op: 'noop' }] },

  // --- local items ---
  { id: 'local-1', list: [], say: 'ewedu, ponmo, titus fish and agege bread', via: 'code', expect: [{ op: 'add', items: [{ name: 'ewedu' }, { name: 'ponmo' }, { name: 'titus fish' }, { name: 'agege bread' }] }] },
  { id: 'local-2', list: ['Garri', 'Indomie'], say: 'I have garri already', via: 'code', expect: [{ op: 'check', items: ['garri'] }] },
];
