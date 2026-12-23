import { applyOps, emptyList } from '../ops';
import { route } from '../router';
import type { ListState } from '../types';

// A confused person: half sentences, fillers, repeats, contradictions, nonsense, shouting.
const CONFUSED = [
  '', ' ', 'um', 'uh so', 'add', 'add add add', 'milk milk milk', 'no', 'no no no', 'yes', 'wait', 'actually', 'never mind',
  'add milk no remove milk no add it', 'tick', 'tick the', 'remove', 'remove everything', 'delete it', 'that one', 'the other one',
  'ADD MILK', 'Add Milk!!!', 'add milk???', 'add   milk', 'add milk,', ',,,,', '...', 'and and and', 'then then', 'add and',
  'i have', 'i have nothing', 'i dont know', 'what', 'what do i say', 'hello', 'chilp', 'chilp chilp', 'hey chilp add milk',
  'add a', 'add the', 'add 5', 'add 0 milk', 'add -3 eggs', 'add 99999999 bags of rice', 'add ' + 'very '.repeat(200) + 'long item',
  'tick milk and and bread', 'take off', 'take milk', 'take milk off off', 'undo undo undo undo', 'clear clear', 'sort', 'sort it', 'sort by',
  'add milk then', 'then add milk', 'add milk. . . add eggs', 'add 🥛', 'add ẹ̀wà àgànyìn', 'add jollof rice and chicken and plantain and',
  'put it back put it back', 'uncheck everything', 'i already have everything', 'i have it already', 'got it', 'done', 'done done',
  "add <script>alert(1)</script>", 'add "quoted" item', "add it's", 'add a/b', 'add \n newline', 'remove milk milk', 'rename', 'move',
];
const NORMAL = ['add milk', 'eggs and bread', 'tick milk', 'i already have bread', 'take eggs off', 'sort by aisle', 'one list again', 'undo', 'add two cartons of juice', 'we need rice and beans', 'remove rice', 'add coffee and tick juice', 'clear the list'];

function rng(seed: number) { return () => (seed = (seed * 1664525 + 1013904223) % 4294967296) / 4294967296; }

test('confused input never crashes and never corrupts the list', () => {
  let s: ListState = emptyList(); let h: ListState[] = [];
  for (const u of CONFUSED) {
    const ops = route(u) ?? [{ op: 'noop' as const }];
    const r = applyOps(s, ops, h); s = r.state; h = r.history;
    for (const i of s.items) { expect(i.name.trim().length).toBeGreaterThan(0); expect(typeof i.id).toBe('string'); }
    expect(new Set(s.items.map((i) => i.id)).size).toBe(s.items.length);
  }
});

test('10,000-turn session: stays fast, bounded, and regroup never loses items', () => {
  const r = rng(42); let s: ListState = emptyList(); let h: ListState[] = [];
  const all = NORMAL.concat(CONFUSED); let worst = 0; let handled = 0;
  const t0 = Date.now();
  for (let n = 0; n < 10000; n++) {
    const u = all[Math.floor(r() * all.length)];
    const a = performance.now();
    const ops = route(u);
    if (ops) handled++;
    const before = s.items.length;
    const res = applyOps(s, ops ?? [{ op: 'noop' }], h);
    worst = Math.max(worst, performance.now() - a);
    if (ops && ops.length === 1 && ops[0].op === 'regroup') expect(res.state.items.length).toBe(before);
    s = res.state; h = res.history;
    expect(h.length).toBeLessThanOrEqual(50);
  }
  const total = Date.now() - t0;
  console.log(`10000 turns in ${total} ms, worst turn ${worst.toFixed(1)} ms, router handled ${(handled / 100).toFixed(1)}%, final list ${s.items.length} items`);
  expect(worst).toBeLessThan(200);
});

test('a 500-item list is still handled quickly', () => {
  let s = applyOps(emptyList(), [{ op: 'add', items: Array.from({ length: 500 }, (_, i) => ({ name: `thing number ${i}` })) }]).state;
  const a = performance.now();
  s = applyOps(s, [{ op: 'regroup', by: 'section' }, { op: 'check', items: ['thing number 250'] }]).state;
  const ms = performance.now() - a;
  console.log(`500-item regroup + check: ${ms.toFixed(1)} ms`);
  expect(s.items.length).toBe(500);
  expect(ms).toBeLessThan(1500);
});

test('what confused input turns into (for review)', () => {
  const odd: string[] = [];
  for (const u of CONFUSED) { const ops = route(u); if (ops && ops[0].op === 'add') odd.push(`${JSON.stringify(u.slice(0, 40))} -> add ${JSON.stringify(ops[0].items.map((i) => i.name.slice(0, 30)))}`); }
  console.log(odd.join('\n'));
});
