import { initParakeet, type ParakeetContext } from 'whisper.rn';
import { MODELS, DEFAULT_STT, modelPath } from '../models/registry';

/**
 * Speech to text, on device. Parakeet TDT runs through whisper.cpp.
 * Audio is 16 kHz mono int16 PCM captured while the button is held.
 */
let ctx: ParakeetContext | null = null;
let loading: Promise<ParakeetContext> | null = null;

export async function loadStt(): Promise<ParakeetContext> {
  if (ctx) return ctx;
  if (loading) return loading;
  const spec = MODELS.find((m) => m.id === DEFAULT_STT)!;
  loading = initParakeet({ filePath: `file://${modelPath(spec)}`, useGpu: true }).then((c) => {
    ctx = c;
    loading = null;
    return c;
  });
  return loading;
}

export function sttReady(): boolean {
  return ctx !== null;
}

/** Join int16 PCM chunks into one buffer. */
export function joinPcm(chunks: ArrayBuffer[]): ArrayBuffer {
  const total = chunks.reduce((n, c) => n + c.byteLength, 0);
  const out = new Uint8Array(total);
  let off = 0;
  for (const c of chunks) { out.set(new Uint8Array(c), off); off += c.byteLength; }
  return out.buffer;
}

export async function transcribe(pcm16k: ArrayBuffer): Promise<{ text: string; ms: number }> {
  const c = await loadStt();
  const t0 = Date.now();
  const { promise } = c.transcribeData(pcm16k, { maxThreads: 4 });
  const res = await promise;
  const text = (res.result ?? '').replace(/\s+/g, ' ').trim();
  return { text, ms: Date.now() - t0 };
}

export async function releaseStt(): Promise<void> {
  if (ctx) { await ctx.release(); ctx = null; }
}
