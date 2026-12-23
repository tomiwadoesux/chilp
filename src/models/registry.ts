import * as FS from 'expo-file-system/legacy';

/** Models are downloaded on first launch, never bundled. All run on the phone. */
export type ModelSpec = {
  id: string;
  kind: 'stt' | 'llm';
  label: string;
  url: string;
  file: string;
  bytes: number;
};

export const MODELS: ModelSpec[] = [
  {
    id: 'parakeet-q4',
    kind: 'stt',
    label: 'Parakeet TDT 0.6B v3 (q4_0)',
    url: 'https://huggingface.co/ggml-org/parakeet-GGUF/resolve/main/ggml-parakeet-tdt-0.6b-v3-q4_0.bin',
    file: 'ggml-parakeet-tdt-0.6b-v3-q4_0.bin',
    bytes: 355_600_000,
  },
  {
    id: 'lfm2-1.2b',
    kind: 'llm',
    label: 'LFM2 1.2B (Q4_K_M)',
    url: 'https://huggingface.co/LiquidAI/LFM2-1.2B-GGUF/resolve/main/LFM2-1.2B-Q4_K_M.gguf',
    file: 'LFM2-1.2B-Q4_K_M.gguf',
    bytes: 730_900_000,
  },
  {
    id: 'llama-3.2-1b',
    kind: 'llm',
    label: 'Llama 3.2 1B Instruct (Q4_K_M)',
    url: 'https://huggingface.co/bartowski/Llama-3.2-1B-Instruct-GGUF/resolve/main/Llama-3.2-1B-Instruct-Q4_K_M.gguf',
    file: 'Llama-3.2-1B-Instruct-Q4_K_M.gguf',
    bytes: 807_700_000,
  },
];

export const DEFAULT_STT = 'parakeet-q4';
export const DEFAULT_LLM = 'lfm2-1.2b';

const dir = () => `${FS.documentDirectory}models/`;

export function modelPath(spec: ModelSpec): string {
  return `${dir()}${spec.file}`;
}

export async function isDownloaded(spec: ModelSpec): Promise<boolean> {
  const info = await FS.getInfoAsync(modelPath(spec));
  // a partial download is not a download
  return info.exists && (info as any).size >= spec.bytes * 0.98;
}

export async function download(spec: ModelSpec, onProgress: (fraction: number) => void): Promise<string> {
  await FS.makeDirectoryAsync(dir(), { intermediates: true }).catch(() => {});
  const dest = modelPath(spec);
  const task = FS.createDownloadResumable(spec.url, dest, {}, (p) => {
    const total = p.totalBytesExpectedToWrite > 0 ? p.totalBytesExpectedToWrite : spec.bytes;
    onProgress(Math.min(1, p.totalBytesWritten / total));
  });
  const res = await task.downloadAsync();
  if (!res || res.status < 200 || res.status >= 300) {
    await FS.deleteAsync(dest, { idempotent: true });
    throw new Error(`download failed (${res?.status ?? 'no response'})`);
  }
  return dest;
}

export async function deleteModel(spec: ModelSpec): Promise<void> {
  await FS.deleteAsync(modelPath(spec), { idempotent: true });
}
