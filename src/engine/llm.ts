import { initLlama, type LlamaContext } from 'llama.rn';
import { MODELS, DEFAULT_LLM, modelPath } from '../models/registry';
import { buildMessages, OPS_SCHEMA, parseModelOps } from '../core/schema';
import type { ListState, Op, Timing } from '../core/types';

/**
 * The language model, on device. It only ever emits a short JSON list of
 * operations, forced by a grammar built from OPS_SCHEMA. It never writes
 * the list and it never speaks.
 */
let ctx: LlamaContext | null = null;
let loading: Promise<LlamaContext> | null = null;
let activeModel = DEFAULT_LLM;

export function setLlmModel(id: string) {
  if (id !== activeModel) { activeModel = id; void releaseLlm(); }
}
export function getLlmModel() { return activeModel; }

export async function loadLlm(): Promise<LlamaContext> {
  if (ctx) return ctx;
  if (loading) return loading;
  const spec = MODELS.find((m) => m.id === activeModel && m.kind === 'llm')!;
  loading = initLlama({
    model: modelPath(spec),
    n_ctx: 2048,
    n_gpu_layers: 99,
    use_mlock: true,
  }).then((c) => {
    ctx = c;
    loading = null;
    return c;
  });
  return loading;
}

export function llmReady(): boolean {
  return ctx !== null;
}

export type ModelAnswer = { ops: Op[]; raw: string; timing: Pick<Timing, 'prefillMs' | 'decodeMs' | 'promptTokens' | 'outputTokens'> };

export async function askModel(state: ListState, utterance: string): Promise<ModelAnswer> {
  const c = await loadLlm();
  const t0 = Date.now();
  let firstTokenAt = 0;
  const res = await c.completion(
    {
      messages: buildMessages(state, utterance),
      response_format: { type: 'json_schema', json_schema: { strict: true, schema: OPS_SCHEMA } },
      n_predict: 160,
      temperature: 0,
      top_k: 1,
      stop: ['\n\n', '</s>'],
    },
    () => { if (!firstTokenAt) firstTokenAt = Date.now(); },
  );
  const t1 = Date.now();
  const raw = res.text ?? res.content ?? '';
  const timings: any = (res as any).timings ?? {};
  return {
    ops: parseModelOps(raw),
    raw,
    timing: {
      prefillMs: timings.prompt_ms ?? (firstTokenAt ? firstTokenAt - t0 : t1 - t0),
      decodeMs: timings.predicted_ms ?? (firstTokenAt ? t1 - firstTokenAt : 0),
      promptTokens: timings.prompt_n,
      outputTokens: timings.predicted_n,
    },
  };
}

/** A short title, from the model on the phone. */
export async function titleOnPhone(text: string): Promise<string> {
  const c = await loadLlm();
  const res = await c.completion({
    messages: [
      { role: 'system', content: 'You name voice notes. Answer with the title only: two to four words saying what the note is about, in its own language. No quotes, no full stop.' },
      { role: 'user', content: 'milk, eggs, tomatoes and coffee beans' }, { role: 'assistant', content: 'Groceries' },
      { role: 'user', content: 'The landlord wants the second half of the rent before the 15th, not after.' }, { role: 'assistant', content: 'Rent before the 15th' },
      { role: 'user', content: text.slice(0, 800) },
    ],
    n_predict: 16, temperature: 0, top_k: 1, stop: ['\n', '</s>'],
  });
  return res.text ?? res.content ?? '';
}

export async function releaseLlm(): Promise<void> {
  if (ctx) { await ctx.release(); ctx = null; }
}
