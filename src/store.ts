import { create } from 'zustand';
import * as FS from 'expo-file-system/legacy';
import { emptyList } from './core/ops';
import type { ListState, Timing } from './core/types';
import type { Turn } from './engine/pipeline';

export type Phase = 'setup' | 'idle' | 'listening' | 'transcribing' | 'thinking';

type Store = {
  list: ListState;
  history: ListState[];
  phase: Phase;
  transcript: string;
  lastTiming: Timing | null;
  lastNote: string;
  turns: number;
  sttLoaded: boolean;
  llmLoaded: boolean;
  setPhase: (p: Phase) => void;
  setTranscript: (t: string) => void;
  commit: (turn: Turn, history: ListState[]) => void;
  setLoaded: (which: 'stt' | 'llm', v: boolean) => void;
  reset: () => void;
  hydrate: () => Promise<void>;
};

const stateFile = () => `${FS.documentDirectory}list.json`;

export const useStore = create<Store>((set, get) => ({
  list: emptyList(),
  history: [],
  phase: 'setup',
  transcript: '',
  lastTiming: null,
  lastNote: '',
  turns: 0,
  sttLoaded: false,
  llmLoaded: false,
  setPhase: (phase) => set({ phase }),
  setTranscript: (transcript) => set({ transcript }),
  commit: (turn, history) => {
    const note = turn.result.rejected.length
      ? turn.result.rejected.map((r) => r.reason).join('; ')
      : turn.ops.some((o) => o.op === 'noop')
        ? (turn.ops.find((o) => o.op === 'noop') as any).reason ?? 'nothing to change'
        : '';
    set({ list: turn.result.state, history, lastTiming: turn.timing, lastNote: note, turns: get().turns + 1 });
    FS.writeAsStringAsync(stateFile(), JSON.stringify(turn.result.state)).catch(() => {});
  },
  setLoaded: (which, v) => set(which === 'stt' ? { sttLoaded: v } : { llmLoaded: v }),
  reset: () => {
    set({ list: emptyList(), history: [], transcript: '', lastTiming: null, lastNote: '' });
    FS.deleteAsync(stateFile(), { idempotent: true }).catch(() => {});
  },
  hydrate: async () => {
    try {
      const info = await FS.getInfoAsync(stateFile());
      if (info.exists) set({ list: JSON.parse(await FS.readAsStringAsync(stateFile())) });
    } catch { /* fresh list */ }
  },
}));
