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
  const path = modelPath(spec);
  // Some phones (and the emulator) cannot load with the GPU or the file:// form,
  // so fall back step by step and report the last error only if every way fails.
  const tries = [
    { filePath: `file://${path}`, useGpu: true },
    { filePath: `file://${path}`, useGpu: false },
    { filePath: path, useGpu: false },
  ];
  loading = (async () => {
    let last: unknown;
    for (const t of tries) {
      try {
        const c = await initParakeet(t);
        ctx = c;
        return c;
      } catch (e) {
        last = e;
      }
    }
    throw last;
  })().finally(() => {
    loading = null;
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
