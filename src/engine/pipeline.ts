import { route, pointersFor } from '../core/router';
import { applyOps } from '../core/ops';
import type { ListState, Op, OpResult, Timing } from '../core/types';
import { askModel } from './llm';
import { cloudIntent } from './cloud';

export type Turn = {
  utterance: string;
  ops: Op[];
  result: OpResult;
  timing: Timing;
  raw?: string;
};

/**
 * Transcript in, edited list out. Code first, model only when code is unsure.
 */
export async function handleUtterance(
  utterance: string,
  state: ListState,
  history: ListState[],
  opts: { sttMs?: number; model: 'device' | 'cloud' | 'none' },
): Promise<Turn & { history: ListState[] }> {
  const t0 = Date.now();
  let ops = route(utterance, pointersFor(state.items));
  let source: Timing['source'] = 'code';
  let raw: string | undefined;
  let modelTiming: Partial<Timing> = {};
  const routeMs = Date.now() - t0;

  if (!ops) {
    if (opts.model === 'none') {
      ops = [{ op: 'noop', reason: 'the language model is not ready yet' }];
    } else if (opts.model === 'cloud') {
      source = 'model';
      const a = await cloudIntent(state, utterance);
      ops = a.ops.length ? a.ops : [{ op: 'noop', reason: 'not sure what to change' }];
      raw = a.raw;
      modelTiming = { decodeMs: a.ms };
    } else {
      source = 'model';
      const a = await askModel(state, utterance);
      ops = a.ops.length ? a.ops : [{ op: 'noop', reason: 'not sure what to change' }];
      raw = a.raw;
      modelTiming = a.timing;
    }
  }

  const r = applyOps(state, ops, history);
  const totalMs = Date.now() - t0 + (opts.sttMs ?? 0);
  return {
    utterance,
    ops,
    result: r,
    history: r.history,
    raw,
    timing: { sttMs: opts.sttMs, routeMs, totalMs, source, ...modelTiming },
  };
}
