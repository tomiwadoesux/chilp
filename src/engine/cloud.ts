import { Buffer } from 'buffer';
import { listForPrompt } from '../core/ops';
import { parseModelOps } from '../core/schema';
import { parseActs, type Act } from '../core/brain';
import type { ListState, Op } from '../core/types';

/** The Xchilp server. It holds the gateway sign-in, so no key ever ships in the app. */
const SERVER = 'https://chilp-server.vercel.app';

async function post(path: string, body: unknown, ms: number): Promise<any> {
  const ctl = new AbortController();
  const timer = setTimeout(() => ctl.abort(), ms);
  try {
    const res = await fetch(SERVER + path, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify(body),
      signal: ctl.signal,
    });
    if (!res.ok) throw new Error(res.status === 429 ? 'Too many requests, try again in a minute' : `The cloud did not answer (${res.status})`);
    return await res.json();
  } catch (e: any) {
    if (e?.name === 'AbortError') throw new Error('The cloud took too long. Check your connection');
    if (String(e?.message ?? e).includes('Network request failed')) throw new Error('No connection to the cloud');
    throw e;
  } finally {
    clearTimeout(timer);
  }
}

/** 16 kHz mono int16 PCM wrapped as a WAV file, base64. */
function wavBase64(pcm: ArrayBuffer, rate = 16000): string {
  const data = Buffer.from(pcm);
  const h = Buffer.alloc(44);
  h.write('RIFF', 0); h.writeUInt32LE(36 + data.length, 4); h.write('WAVE', 8);
  h.write('fmt ', 12); h.writeUInt32LE(16, 16); h.writeUInt16LE(1, 20); h.writeUInt16LE(1, 22);
  h.writeUInt32LE(rate, 24); h.writeUInt32LE(rate * 2, 28); h.writeUInt16LE(2, 32); h.writeUInt16LE(16, 34);
  h.write('data', 36); h.writeUInt32LE(data.length, 40);
  return Buffer.concat([h, data]).toString('base64');
}

export async function cloudTranscribe(pcm16k: ArrayBuffer): Promise<{ text: string; ms: number }> {
  const t0 = Date.now();
  // The server takes clips up to about 40 seconds.
  const max = 16000 * 2 * 40;
  const clip = pcm16k.byteLength > max ? pcm16k.slice(0, max) : pcm16k;
  const out = await post('/api/transcribe', { audio: wavBase64(clip) }, 20000);
  return { text: String(out?.text ?? '').replace(/\s+/g, ' ').trim(), ms: Date.now() - t0 };
}

/** A short title for what was said. */
export async function cloudTitle(text: string): Promise<string> {
  const out = await post('/api/note', { job: 'title', text: text.slice(0, 1500) }, 9000);
  return String(out?.title ?? '');
}

/** Spoken lines shared out over the columns of a table. */
export async function cloudTable(columns: string[], lines: string[]): Promise<{ columns: string[]; rows: string[][] }> {
  const out = await post('/api/note', { job: 'table', columns: columns.filter(Boolean).length ? columns : [], lines: lines.slice(0, 30).map((l) => l.slice(0, 400)) }, 9000);
  return { columns: out?.columns ?? [], rows: out?.rows ?? [] };
}

export async function cloudIntent(state: ListState, said: string): Promise<{ ops: Op[]; raw: string; ms: number }> {
  const t0 = Date.now();
  const out = await post('/api/intent', { said, list: listForPrompt(state) }, 12000);
  const raw = JSON.stringify({ ops: out?.ops ?? [] });
  return { ops: parseModelOps(raw), raw, ms: Date.now() - t0 };
}

/** What was said, understood by the cloud from what is on screen: a short list of actions. */
export async function cloudBrain(screen: string, said: string): Promise<{ acts: Act[]; ms: number }> {
  const t0 = Date.now();
  const out = await post('/api/brain', { screen, said }, 7000);
  return { acts: parseActs(out), ms: Date.now() - t0 };
}
