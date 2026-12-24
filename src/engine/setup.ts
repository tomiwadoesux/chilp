import { MODELS, DEFAULT_LLM, DEFAULT_STT, download, isDownloaded } from '../models/registry';
import { loadStt } from './stt';
import { loadLlm } from './llm';
import { useStore } from '../store';

const specs = () => MODELS.filter((m) => m.id === DEFAULT_STT || m.id === DEFAULT_LLM);
export const totalMb = () => Math.round(specs().reduce((n, s) => n + s.bytes, 0) / 1e6);

let running: Promise<void> | null = null;

/** True when both model files are already on the phone. */
export async function modelsOnPhone(): Promise<boolean> {
  for (const s of specs()) if (!(await isDownloaded(s))) return false;
  return true;
}

/**
 * Download (if needed) and load the on-device models. Safe to call twice.
 * The app keeps working through the cloud while this runs.
 */
export function startDeviceSetup(): Promise<void> {
  if (running) return running;
  const st = useStore.getState();
  running = (async () => {
    try {
      const all = specs();
      const total = all.reduce((n, s) => n + s.bytes, 0);
      let done = 0;
      st.set({ download: { state: 'downloading', pct: 0 } });
      for (const s of all) {
        if (!(await isDownloaded(s))) {
          await download(s, (f) => st.set({ download: { state: 'downloading', pct: (done + f * s.bytes) / total } }));
        }
        done += s.bytes;
        st.set({ download: { state: 'downloading', pct: done / total } });
      }
      st.set({ download: { state: 'loading', pct: 1 } });
      await loadStt();
      st.set({ sttLoaded: true });
      await loadLlm();
      st.set({ llmLoaded: true, download: { state: 'ready', pct: 1 }, mode: 'device' });
    } catch (e: any) {
      st.set({ download: { state: 'error', pct: 0, error: String(e?.message ?? e) } });
    } finally {
      running = null;
    }
  })();
  return running;
}
