import React, { createContext, useContext, useEffect, useRef, useState } from 'react';
import * as Haptics from 'expo-haptics';
import { useAudioStream, requestRecordingPermissionsAsync, getRecordingPermissionsAsync, setAudioModeAsync } from 'expo-audio';
import { useStore } from '../store';
import { joinPcm, transcribe } from './stt';
import { cloudTranscribe } from './cloud';
import { handleUtterance } from './pipeline';
import { parseAppCommand } from '../core/appcmd';
import { logTurn } from '../log';

const RATE = 16000;

type Voice = { permitted: boolean; ask: () => Promise<boolean>; pressIn: () => void; pressOut: () => void };
const Ctx = createContext<Voice>({ permitted: false, ask: async () => false, pressIn: () => {}, pressOut: () => {} });
export const useVoice = () => useContext(Ctx);

/** One microphone for the whole app. Hold to talk from Home or from a note. */
export function VoiceProvider({ children }: { children: React.ReactNode }) {
  const chunks = useRef<ArrayBuffer[]>([]);
  const [permitted, setPermitted] = useState(false);

  const { stream } = useAudioStream({
    sampleRate: RATE,
    channels: 1,
    encoding: 'int16',
    onBuffer: (b) => { chunks.current.push(b.data); },
  });

  useEffect(() => {
    getRecordingPermissionsAsync().then((p) => setPermitted(p.granted)).catch(() => {});
    setAudioModeAsync({ allowsRecording: true, playsInSilentMode: true }).catch(() => {});
  }, []);

  async function ask() {
    const p = await requestRecordingPermissionsAsync();
    setPermitted(p.granted);
    return p.granted;
  }

  async function pressIn() {
    const st = useStore.getState();
    if (st.phase !== 'idle') return;
    if (!permitted && !(await ask())) { st.set({ error: 'Microphone access is off' }); return; }
    chunks.current = [];
    st.set({ error: '', transcript: '', lastNote: '' });
    try {
      await stream.start();
      st.set({ phase: 'listening' });
      void Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Medium);
    } catch (e: any) {
      st.set({ error: `Microphone: ${e?.message ?? e}` });
    }
  }

  async function pressOut() {
    const st = useStore.getState();
    if (st.phase !== 'listening') return;
    stream.stop();
    void Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light);
    const actualRate = stream.sampleRate || RATE;
    st.set({ phase: 'transcribing' });
    try {
      let pcm = joinPcm(chunks.current);
      if (actualRate !== RATE) pcm = resample(pcm, actualRate, RATE);
      if (pcm.byteLength < RATE * 2 * 0.3) return; // under 300 ms of audio

      // Speech: on the phone once its model is loaded, otherwise through the cloud.
      const onDevice = st.mode === 'device' && st.sttLoaded;
      const stt = onDevice ? await transcribe(pcm) : await cloudTranscribe(pcm);
      st.set({ transcript: stt.text });
      if (!stt.text) return;

      // App commands first: "open lists", "pin this", "move this to work".
      const cmd = parseAppCommand(stt.text);
      if (cmd) {
        const out = useStore.getState().perform(cmd);
        st.set({ lastNote: out.note, lastTiming: null, tick: useStore.getState().tick + 1 });
        void Haptics.notificationAsync(out.ok ? Haptics.NotificationFeedbackType.Success : Haptics.NotificationFeedbackType.Warning);
        return;
      }

      // Anything else is written into a note: the one on screen, or a fresh one.
      st.set({ phase: 'thinking' });
      let now = useStore.getState();
      let noteId = now.currentNoteId();
      if (!noteId) {
        const fresh = now.addNote(now.currentFolder() ?? 'Inbox');
        noteId = fresh.id;
        now.push({ name: 'note', id: fresh.id });
        now = useStore.getState();
      }
      const note = now.notes.find((n) => n.id === noteId)!;
      // A text note or a poem takes the words as they are; only lists go through the list brain.
      if (note.kind === 'text' || note.kind === 'poem') {
        const said = useStore.getState().say(noteId, stt.text);
        st.set({ lastNote: said, lastTiming: { totalMs: stt.ms, source: 'code', sttMs: stt.ms } as any, tick: useStore.getState().tick + 1 });
        void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
        return;
      }
      const model = st.mode === 'device' && st.llmLoaded ? 'device' : 'cloud';
      const turn = await handleUtterance(stt.text, note.list, now.histories[noteId] ?? [], { sttMs: stt.ms, model });
      useStore.getState().commit(noteId, turn, turn.history);
      st.set({ tick: useStore.getState().tick + 1 });
      void logTurn(note.list, turn);
      void Haptics.notificationAsync(
        turn.result.rejected.length && !turn.result.applied.length
          ? Haptics.NotificationFeedbackType.Warning
          : Haptics.NotificationFeedbackType.Success,
      );
    } catch (e: any) {
      st.set({ error: String(e?.message ?? e) });
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Error);
    } finally {
      useStore.getState().set({ phase: 'idle' });
    }
  }

  return <Ctx.Provider value={{ permitted, ask, pressIn, pressOut }}>{children}</Ctx.Provider>;
}

/** Linear resample int16 PCM if the mic refused 16 kHz. */
function resample(pcm: ArrayBuffer, from: number, to: number): ArrayBuffer {
  const src = new Int16Array(pcm);
  const n = Math.floor((src.length * to) / from);
  const out = new Int16Array(n);
  for (let i = 0; i < n; i++) {
    const pos = (i * from) / to;
    const a = Math.floor(pos);
    const b = Math.min(a + 1, src.length - 1);
    const f = pos - a;
    out[i] = src[a] * (1 - f) + src[b] * f;
  }
  return out.buffer;
}
