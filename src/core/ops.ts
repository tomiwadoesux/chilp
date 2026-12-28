import type { Item, ListState, Op, OpResult } from './types';
import { resolveItem, similarity } from './fuzzy';
import { sectionFor, SECTION_ORDER } from './sections';

let counter = 0;
export function newId(): string {
  counter += 1;
  return `${Date.now().toString(36)}-${counter}`;
}

export function emptyList(title = 'Grocery list'): ListState {
  return { title, items: [], grouped: false };
}

function cleanName(n: string): string {
  return n.replace(/\s+/g, ' ').trim().replace(/^./, (c) => c.toUpperCase());
}

function sortGrouped(items: Item[]): Item[] {
  const rank = (s?: string) => {
    const i = SECTION_ORDER.indexOf(s ?? 'Other');
    return i < 0 ? SECTION_ORDER.length : i;
  };
  return [...items].sort((a, b) => rank(a.section) - rank(b.section));
}

/**
 * Apply a list of ops. Every op is validated against the current state;
 * anything that refers to an item that does not exist, or would lose items,
 * is rejected rather than guessed. The model is untrusted input.
 */
export function applyOps(state: ListState, ops: Op[], history: ListState[] = []): OpResult & { history: ListState[] } {
  let cur: ListState = { ...state, items: state.items.map((i) => ({ ...i })) };
  const applied: Op[] = [];
  const rejected: { op: Op; reason: string }[] = [];
  const hist = [...history];

  const snapshot = () => {
    hist.push({ ...cur, items: cur.items.map((i) => ({ ...i })) });
    if (hist.length > 50) hist.shift();
  };

  for (const op of ops) {
    switch (op.op) {
      case 'add': {
        if (!op.items?.length) { rejected.push({ op, reason: 'nothing to add' }); break; }
        snapshot();
        for (const raw of op.items) {
          const name = cleanName(raw.name ?? '');
          if (!name) continue;
          const dup = cur.items.find((i) => similarity(name, i.name) === 1);
          if (dup) {
            if (raw.qty) dup.qty = raw.qty;
            dup.checked = false;
            continue;
          }
          const item: Item = { id: newId(), name, checked: false, qty: raw.qty || undefined };
          if (cur.grouped) item.section = sectionFor(name);
          cur.items.push(item);
        }
        if (cur.grouped) cur.items = sortGrouped(cur.items);
        applied.push(op);
        break;
      }
      case 'check':
      case 'uncheck':
      case 'remove': {
        const targets: Item[] = [];
        const problems: string[] = [];
        for (const ref of op.items ?? []) {
          const r = resolveItem(ref, cur.items);
          if (r.item) targets.push(r.item);
          else if (r.ambiguous.length) problems.push(`"${ref}" could be ${r.ambiguous.map((i) => i.name).join(' or ')}`);
          else problems.push(`"${ref}" is not on the list`);
        }
        if (targets.length === 0) { rejected.push({ op, reason: problems.join('; ') || 'no items' }); break; }
        snapshot();
        if (op.op === 'remove') {
          const ids = new Set(targets.map((t) => t.id));
          cur.items = cur.items.filter((i) => !ids.has(i.id));
        } else {
          for (const t of targets) t.checked = op.op === 'check';
        }
        applied.push({ ...op, items: targets.map((t) => t.name) } as Op);
        if (problems.length) rejected.push({ op: { ...op, items: [] } as Op, reason: problems.join('; ') });
        break;
      }
      case 'rename': {
        const r = resolveItem(op.from, cur.items);
        if (!r.item) { rejected.push({ op, reason: `"${op.from}" is not on the list` }); break; }
        snapshot();
        r.item.name = cleanName(op.to);
        if (op.qty) r.item.qty = op.qty;
        if (cur.grouped) { r.item.section = sectionFor(r.item.name); cur.items = sortGrouped(cur.items); }
        applied.push(op);
        break;
      }
      case 'move': {
        const r = resolveItem(op.item, cur.items);
        if (!r.item) { rejected.push({ op, reason: `"${op.item}" is not on the list` }); break; }
        snapshot();
        const rest = cur.items.filter((i) => i.id !== r.item!.id);
        cur.items = op.to === 'top' ? [r.item, ...rest] : [...rest, r.item];
        cur.grouped = false;
        applied.push(op);
        break;
      }
      case 'regroup': {
        snapshot();
        const before = cur.items.length;
        if (op.by === 'section') {
          cur.items = sortGrouped(cur.items.map((i) => ({ ...i, section: sectionFor(i.name) })));
          cur.grouped = true;
        } else {
          cur.items = cur.items.map((i) => ({ ...i, section: undefined }));
          cur.grouped = false;
        }
        if (cur.items.length !== before) { // can never happen, but this is the contract
          cur = hist.pop()!;
          rejected.push({ op, reason: 'regroup would lose items' });
          break;
        }
        applied.push(op);
        break;
      }
      case 'clear': {
        snapshot();
        cur.items = [];
        applied.push(op);
        break;
      }
      case 'undo': {
        const prev = hist.pop();
        if (!prev) { rejected.push({ op, reason: 'nothing to undo' }); break; }
        cur = prev;
        applied.push(op);
        break;
      }
      case 'noop':
        applied.push(op);
        break;
      default:
        rejected.push({ op, reason: 'unknown op' });
    }
  }
  return { state: cur, applied, rejected, history: hist };
}

/** Compact text form of the list for the model prompt. */
export function listForPrompt(state: ListState): string {
  if (state.items.length === 0) return '(empty)';
  return state.items
    .map((i, n) => `${n + 1}. ${i.checked ? '[x]' : '[ ]'} ${i.name}${i.qty ? ` (${i.qty})` : ''}`)
    .join('\n');
}
