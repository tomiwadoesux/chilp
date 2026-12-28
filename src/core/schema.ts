import type { ListState, Op } from './types';
import { listForPrompt } from './ops';

/** JSON schema the model is forced to follow (llama.cpp grammar). Short on purpose. */
export const OPS_SCHEMA = {
  type: 'object',
  properties: {
    ops: {
      type: 'array',
      maxItems: 6,
      items: {
        type: 'object',
        properties: {
          op: { type: 'string', enum: ['add', 'check', 'uncheck', 'remove', 'rename', 'move', 'regroup', 'clear', 'undo', 'noop'] },
          items: {
            type: 'array',
            maxItems: 12,
            items: { type: 'string' },
          },
          from: { type: 'string' },
          to: { type: 'string' },
          item: { type: 'string' },
          by: { type: 'string', enum: ['section', 'none'] },
          reason: { type: 'string' },
        },
        required: ['op'],
        additionalProperties: false,
      },
    },
  },
  required: ['ops'],
  additionalProperties: false,
} as const;

export const SYSTEM_PROMPT = `You edit a shopping list by voice. You never write the list. You output only JSON: {"ops":[...]}.
Ops: add (items: names, quantity in the name is fine), check (items already bought or already owned), uncheck, remove (take off the list), rename (from,to), move (item, to: top|bottom), regroup (by: section|none), clear, undo, noop (reason).
Rules: use item names exactly as they appear on the list when referring to existing items. "I already have X" means check X. "Take X off" means remove. "Actually, Y" after adding X means fix X to Y. Never invent items the person did not say. If unsure, noop with a reason.`;

export const FEW_SHOT: { list: string; say: string; ops: Op[] }[] = [
  {
    list: '(empty)',
    say: 'milk, eggs, bananas, bread, butter, diet coke and peanut butter',
    ops: [{ op: 'add', items: ['milk', 'eggs', 'bananas', 'bread', 'butter', 'diet coke', 'peanut butter'].map((name) => ({ name })) }],
  },
  {
    list: '1. [ ] Milk\n2. [ ] Eggs\n3. [ ] Bananas\n4. [ ] Bread',
    say: "and then actually, I think I have bananas and bread already",
    ops: [{ op: 'check', items: ['Bananas', 'Bread'] }],
  },
  {
    list: '1. [ ] Milk\n2. [ ] Yogurt',
    say: 'the yogurt, make it greek yogurt',
    ops: [{ op: 'rename', from: 'Yogurt', to: 'Greek yogurt' }],
  },
  {
    list: '1. [ ] Milk\n2. [ ] Eggs\n3. [ ] Coffee',
    say: 'can you separate these by section of the grocery store',
    ops: [{ op: 'regroup', by: 'section' }],
  },
  {
    list: '1. [ ] Milk',
    say: 'what time is it',
    ops: [{ op: 'noop', reason: 'not a list edit' }],
  },
];

export function buildMessages(state: ListState, utterance: string) {
  const msgs: { role: 'system' | 'user' | 'assistant'; content: string }[] = [{ role: 'system', content: SYSTEM_PROMPT }];
  for (const ex of FEW_SHOT) {
    msgs.push({ role: 'user', content: `LIST:\n${ex.list}\nSAID: ${ex.say}` });
    msgs.push({ role: 'assistant', content: JSON.stringify({ ops: ex.ops }) });
  }
  msgs.push({ role: 'user', content: `LIST:\n${listForPrompt(state)}\nSAID: ${utterance}` });
  return msgs;
}

/** Turn the model's loose JSON into typed ops. Anything malformed is dropped. */
export function parseModelOps(text: string): Op[] {
  const start = text.indexOf('{');
  const end = text.lastIndexOf('}');
  if (start < 0 || end < 0) return [];
  let parsed: any;
  try { parsed = JSON.parse(text.slice(start, end + 1)); } catch { return []; }
  const raw = Array.isArray(parsed?.ops) ? parsed.ops : [];
  const ops: Op[] = [];
  for (const o of raw) {
    if (!o || typeof o.op !== 'string') continue;
    // For one thing the model often says "item" where it was asked for "items". It is the same answer.
    const items: string[] = (Array.isArray(o.items) ? o.items : typeof o.item === 'string' ? [o.item] : []).filter((x: any) => typeof x === 'string' && x.trim());
    switch (o.op) {
      case 'add': if (items.length) ops.push({ op: 'add', items: items.map((name) => ({ name })) }); break;
      case 'check': case 'uncheck': case 'remove': if (items.length) ops.push({ op: o.op, items }); break;
      case 'rename': if (typeof o.from === 'string' && typeof o.to === 'string') ops.push({ op: 'rename', from: o.from, to: o.to }); break;
      case 'move': if (typeof o.item === 'string') ops.push({ op: 'move', item: o.item, to: o.to === 'bottom' ? 'bottom' : 'top' }); break;
      case 'regroup': ops.push({ op: 'regroup', by: o.by === 'none' ? 'none' : 'section' }); break;
      case 'clear': case 'undo': ops.push({ op: o.op }); break;
      case 'noop': ops.push({ op: 'noop', reason: typeof o.reason === 'string' ? o.reason : undefined }); break;
    }
  }
  return ops;
}
