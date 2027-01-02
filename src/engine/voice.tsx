import React, { createContext, useContext, useEffect, useRef, useState } from 'react';
import { AppState } from 'react-native';
import { Buffer } from 'buffer';
import * as FS from 'expo-file-system/legacy';
import * as Haptics from 'expo-haptics';
import { useAudioStream, requestRecordingPermissionsAsync, getRecordingPermissionsAsync, setAudioModeAsync } from 'expo-audio';
import { couldBeALine, leavingWord } from '../core/leaving';
import { useStore } from '../store';
import { transcribe } from './stt';
import { cloudTranscribe } from './cloud';
import { handleUtterance } from './pipeline';
import { parseAppCommand, plainAppCommand } from '../core/appcmd';
import { formatCommand } from '../core/format';
import { atOnce, think } from './think';
import { Phrases } from '../core/phrases';
import { thud } from '../ui/bloom';
import { hearLevel } from '../ui/level';
import { logTurn } from '../log';

const RATE = 16000;
/** Set only while the film build is made (film-android.yml). In every other build this is false and the clip code is dead. */
const FILM = process.env.EXPO_PUBLIC_FILM === '1';
/** How often the phrase still being said is read back, so words show before the pause. */
const PEEK_MS = 2500;

type Voice = {
  permitted: boolean;
  ask: () => Promise<boolean>;
  /** The mic inside a note: start, or stop. */
  toggle: () => void;
  /** The mic inside a note, let go after a hold. */
  release: () => void;
  /** The New note button: listen, finger lifted after a hold, done, never mind. */
  listen: () => void;
  letGo: () => void;
  finish: () => void;
  cancel: () => void;
  /** Search: listen, finger lifted after a hold, done, use the keyboard instead, never mind. */
  seek: () => void;
  askLetGo: () => void;
  askDone: () => void;
  askType: () => void;
  askCancel: () => void;
};
const none = () => {};
const Ctx = createContext<Voice>({ permitted: false, ask: async () => false, toggle: none, release: none, listen: none, letGo: none, finish: none, cancel: none, seek: none, askLetGo: none, askDone: none, askType: none, askCancel: none });
export const useVoice = () => useContext(Ctx);

/**
 * One microphone for the whole app. While it is on, every phrase is written at the pause after it, and the
 * phrase in progress is read back every few seconds, so words land while the person is still talking.
 */
export function VoiceProvider({ children }: { children: React.ReactNode }) {
  const phrases = useRef(new Phrases(RATE));
  const rate = useRef(RATE);
  const queue = useRef<ArrayBuffer[]>([]);
  const draining = useRef<Promise<void> | null>(null);
  /** Each time the mic is turned on is one take. Anything that comes back from an older take is ignored. */
  const take = useRef(0);
  const starting = useRef<Promise<void> | null>(null);
  const askedNow = useRef(false);
  const finishing = useRef(false);
  const peeking = useRef(false);
  const [permitted, setPermitted] = useState(false);

  const { stream } = useAudioStream({
    sampleRate: RATE,
    channels: 1,
    encoding: 'int16',
    onBuffer: (b) => {
      if (useStore.getState().phase !== 'listening') return;
      const pcm = new Int16Array(b.data);
      hearLevel(pcm);
      for (const p of phrases.current.push(pcm)) hear(p);
    },
  });

  useEffect(() => {
    useStore.setState({ tell: (text) => { if (useStore.getState().phase === 'idle') { useStore.getState().set({ phase: 'thinking' }); void write(null, take.current, text).finally(() => { if (useStore.getState().phase === 'thinking') useStore.getState().set({ phase: 'idle' }); }); } } });
    getRecordingPermissionsAsync().then((p) => setPermitted(p.granted)).catch(() => {});
    setAudioModeAsync({ allowsRecording: true, playsInSilentMode: true }).catch(() => {});
    // Never keep listening from the background; what was said is kept.
    const sub = AppState.addEventListener('change', (a) => {
      if (a !== 'background') return;
      const c = useStore.getState().compose;
      if (c === 'hear') void finish(); else if (c === 'ask') void askDone(); else void stop();
    });
    const timer = setInterval(() => void peek(), PEEK_MS);
    return () => { sub.remove(); clearInterval(timer); };
  }, []);

  async function ask() {
    const p = await requestRecordingPermissionsAsync();
    setPermitted(p.granted);
    return p.granted;
  }

  function start() {
    if (starting.current) return starting.current;
    starting.current = begin().finally(() => { starting.current = null; });
    return starting.current;
  }

  async function begin() {
    const st = useStore.getState();
    const mine = ++take.current;
    askedNow.current = false;
    st.set({ error: '', transcript: '', lastNote: '', live: '', change: '' });
    try {
      if (!permitted) {
        askedNow.current = true;
        if (!(await ask())) throw new Error('Xchilp cannot hear you. Allow the microphone in the phone’s settings.');
        if (take.current !== mine) return;
      }
      queue.current = [];
      phrases.current = new Phrases(RATE);
      rate.current = RATE;
      st.set({ phase: 'listening' });
      if (FILM && (await playClip(mine))) { feel(); return; }
      await stream.start();
      if (take.current !== mine) { try { stream.stop(); } catch { /* already stopped */ } return; }
      rate.current = stream.sampleRate || RATE;
      if (rate.current !== RATE) phrases.current = new Phrases(rate.current);
      // The microphone is running: this is the moment to feel it.
      feel();
    } catch (e: any) {
      if (take.current !== mine) return;
      st.set({ phase: 'idle', error: String(e?.message ?? e) });
      if (useStore.getState().compose === 'hear') useStore.getState().settle();
      // No microphone: Search carries on with the keyboard.
      if (useStore.getState().compose === 'ask') askType();
    }
  }

  /** Filming only: a recorded voice, handed over in tenth-of-a-second pieces at the speed it was spoken, as the mic would. */
  async function playClip(mine: number): Promise<boolean> {
    const file = `${FS.documentDirectory}clip.wav`;
    if (!(await FS.getInfoAsync(file).catch(() => ({ exists: false }))).exists) return false;
    const raw = Buffer.from(await FS.readAsStringAsync(file, { encoding: 'base64' }), 'base64');
    const from = raw.indexOf('data') + 8;
    const pcm = new Int16Array(raw.buffer.slice(raw.byteOffset + from, raw.byteOffset + from + ((raw.length - from) & ~1)));
    let at = 0;
    const timer = setInterval(() => {
      if (take.current !== mine || useStore.getState().phase !== 'listening') { clearInterval(timer); return; }
      const piece = new Int16Array(1600);
      piece.set(pcm.subarray(at, at + 1600)); at += 1600;
      hearLevel(piece);
      for (const p of phrases.current.push(piece)) hear(p);
    }, 100);
    return true;
  }

  /** Turn the mic off and wait for the last words. */
  async function stop() {
    const st = useStore.getState();
    if (st.phase !== 'listening') return;
    st.set({ phase: 'transcribing' });
    const mine = take.current;
    await starting.current;
    try { stream.stop(); } catch { /* already stopped */ }
    const last = phrases.current.flush();
    if (last) hear(last);
    await draining.current;
    if (take.current === mine) useStore.getState().set({ phase: 'idle', live: '' });
  }

  async function finish() {
    const st = useStore.getState();
    if (st.compose !== 'hear') return;
    if (finishing.current) return;
    if (st.phase === 'listening') { finishing.current = true; await stop(); await place(); finishing.current = false; }
    else { take.current++; if (useStore.getState().compose === 'hear') useStore.getState().settle(); }   // let go before the mic was even on
  }

  /** What was said into the New note button finds its place: a new note, another note, or an order to the app. */
  async function place() {
    const st = useStore.getState(), mine = take.current;
    if (st.compose !== 'hear') return;
    const whole = st.spoken.map((x) => x.trim()).filter(Boolean).join(' ');
    // Headings and tables are set out phrase by phrase, and long talk is a note as it is.
    // A note that was given its title is kept as said, not sent to be understood.
    if (!whole || st.spokenTitle || st.spoken.some((p) => formatCommand('', p))) { st.settle(); return; }
    st.set({ phase: 'thinking' });
    const out = atOnce(whole, true) ?? (await think(whole, () => take.current === mine && useStore.getState().compose === 'hear', true));
    if (take.current !== mine) return;
    st.set({ phase: 'idle' });
    if (useStore.getState().compose !== 'hear') return;
    if (!out) { useStore.getState().settle(); return; }
    st.set({ spoken: [], live: '', lastTiming: null, tick: useStore.getState().tick + 1 });
    if (out.target && !out.moved) {
      const change = useStore.getState().change;
      st.set({ transcript: '', lastNote: '' });
      st.showNote(out.target);
      // Only a note that is new goes away again when it is left empty.
      if (!out.made) st.set({ freshId: '' });
      setTimeout(() => useStore.getState().set({ change }), 320);
    } else st.set({ compose: 'idle', transcript: whole, lastNote: out.ask ?? out.note });
    landed(out.ok ? Haptics.NotificationFeedbackType.Success : Haptics.NotificationFeedbackType.Warning);
  }

  function listen() {
    const st = useStore.getState();
    if (st.compose !== 'idle' && st.compose !== 'open') return;
    st.set({ compose: 'hear', spoken: [], spokenTitle: null, live: '' });
    if (st.phase === 'idle') { void start(); return; }
    // The last talk is still being written down. Start the moment that is done.
    const un = useStore.subscribe((s) => {
      if (s.compose !== 'hear') un();
      else if (s.phase === 'idle') { un(); void start(); }
    });
  }

  function letGo() {
    // The phone was asking for permission, which takes the finger away: carry on hands-free.
    if (askedNow.current && useStore.getState().phase !== 'listening') return;
    void finish();
  }

  /** A tap outside: nothing is kept. */
  function cancel() {
    const st = useStore.getState();
    if (st.compose !== 'open' && st.compose !== 'hear') return;
    take.current++;
    queue.current = [];
    try { stream.stop(); } catch { /* not running */ }
    st.set({ compose: 'idle', spoken: [], spokenTitle: null, live: '', phase: 'idle' });
  }

  function toggle() {
    const { phase } = useStore.getState();
    if (phase === 'listening') { void Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light); void stop(); }
    else if (phase === 'idle') void start();
  }

  /** A soft tap as words land in a note, unless it is turned off in Settings. */
  function landed(kind: Haptics.NotificationFeedbackType) { if (useStore.getState().prefs.written) void Haptics.notificationAsync(kind); }

  /** The tap in the hand when recording begins, unless it is turned off in Settings. */
  function feel() { if (useStore.getState().prefs.buzz) thud(); }

  function seek() {
    const st = useStore.getState();
    if (st.compose !== 'idle') return;
    st.set({ compose: 'ask', asking: true, asked: [], live: '', transcript: '', lastNote: '', error: '' });
    if (st.phase === 'idle') void start();
  }
  function askLetGo() {
    if (askedNow.current && useStore.getState().phase !== 'listening') return;
    void askDone();
  }
  async function askDone() {
    if (useStore.getState().compose !== 'ask' || finishing.current) return;
    if (useStore.getState().phase === 'listening') { finishing.current = true; await stop(); finishing.current = false; } else take.current++;
    const st = useStore.getState();
    if (st.compose !== 'ask') return;
    const all = st.asked.join(' ').trim();
    st.set({ asking: false, asked: [], live: '' });
    st.answer(all);
  }
  /** Turn the mic off and keep nothing of it. */
  function hush() {
    take.current++;
    queue.current = [];
    try { stream.stop(); } catch { /* not running */ }
    useStore.getState().set({ asking: false, asked: [], live: '', phase: 'idle' });
  }
  function askType() { if (useStore.getState().compose !== 'ask') return; hush(); useStore.getState().answer('', true); }
  function askCancel() { if (useStore.getState().compose !== 'ask') return; hush(); useStore.getState().set({ compose: 'idle' }); }

  function samples(p: Int16Array): ArrayBuffer {
    const pcm = p.buffer as ArrayBuffer;
    return rate.current === RATE ? pcm : resample(pcm, rate.current, RATE);
  }

  /** Speech: on the phone once its model is loaded, otherwise through the cloud. */
  async function read(pcm: ArrayBuffer) {
    const st = useStore.getState();
    // Filming only: the words are given, so that the film shows what is done with them and not how well a made voice is heard.
    if (FILM) {
      const file = `${FS.documentDirectory}said.txt`;
      if ((await FS.getInfoAsync(file).catch(() => ({ exists: false }))).exists) return { text: (await FS.readAsStringAsync(file)).trim(), ms: 0 };
    }
    return st.mode === 'device' && st.sttLoaded ? transcribe(pcm) : cloudTranscribe(pcm);
  }

  /** Read back the phrase in progress. Only a glimpse: the finished phrase replaces it. */
  async function peek() {
    if (peeking.current || draining.current || useStore.getState().phase !== 'listening') return;
    const so = phrases.current.peek();
    if (!so) return;
    const mine = take.current, which = phrases.current.count;
    peeking.current = true;
    try {
      const r = await read(samples(so));
      if (take.current === mine && phrases.current.count === which && useStore.getState().phase === 'listening') useStore.getState().set({ live: r.text });
    } catch { /* the finished phrase will say what is wrong */ } finally { peeking.current = false; }
  }

  /** Phrases are written in the order they were said, one after another. */
  function hear(p: Int16Array) {
    queue.current.push(samples(p));
    if (draining.current) return;
    const mine = take.current;
    draining.current = (async () => {
      while (queue.current.length) {
        const next = queue.current.shift()!;
        await write(next, mine);
      }
      draining.current = null;
    })();
  }

  async function write(pcm: ArrayBuffer | null, mine: number, given?: string) {
    const st = useStore.getState();
    try {
      const stt = pcm ? await read(pcm) : { text: given ?? '', ms: 0 };
      if (take.current !== mine) return;
      st.set({ live: '' });
      if (!stt.text) return;
      if (useStore.getState().asking) { st.set({ asked: [...useStore.getState().asked, stt.text] }); return; }
      // Said into the New note button: keep the words on the white until the talking is done.
      if (useStore.getState().compose === 'hear') {
        // "Stop" alone, said into the New note button, ends the talk.
        if (leavingWord(stt.text)) { void finish(); return; }
        // An order ("open a new note", "open music", "go home") is carried out at once, while the mic stays on.
        // Whatever was said before it becomes its own note first.
        const order = plainAppCommand(stt.text);
        // A title names the note that is coming; it is not an order to carry out now.
        if (order && order.cmd === 'renameNote') { st.set({ spokenTitle: order.title }); return; }
        if (order) {
          if (useStore.getState().spoken.length) useStore.getState().keepSpoken(false);
          st.set({ compose: 'idle' });
          const out = useStore.getState().perform(order);
          st.set({ transcript: stt.text, lastNote: out.note, change: '', lastTiming: null, tick: useStore.getState().tick + 1 });
          landed(out.ok ? Haptics.NotificationFeedbackType.Success : Haptics.NotificationFeedbackType.Warning);
          return;
        }
        st.set({ spoken: [...useStore.getState().spoken, stt.text] }); return;
      }
      st.set({ transcript: stt.text, error: '', lastNote: '' });

      // A leaving word on its own ends the talk. After "Stop too?" a yes ends it as well.
      const lone = leavingWord(stt.text), offered = useStore.getState().stopOffered;
      useStore.setState({ stopOffered: false });
      if (offered && /^(?:yes|yeah|yep|yes please|sure|do|stop)\b/i.test(stt.text.trim())) { st.set({ lastNote: 'Stopped', change: '' }); void stop(); return; }
      if (lone) {
        const top = useStore.getState().path[useStore.getState().path.length - 1];
        const open = top?.name === 'note' ? useStore.getState().notes.find((n) => n.id === top.id) : undefined;
        if (open && couldBeALine(open.kind) && open.body) {
          // Could be a line of the poem: write it, and ask.
          useStore.getState().say(open.id, stt.text);
          useStore.setState({ stopOffered: true });
          st.set({ lastNote: 'Stop too?', lastTiming: null, tick: useStore.getState().tick + 1 });
          landed(Haptics.NotificationFeedbackType.Warning);
          return;
        }
        st.set({ lastNote: 'Stopped', change: '', lastTiming: null });
        void stop();
        return;
      }

      // What is always said the same way is done at once. Everything else is asked of the cloud, which sees what is on screen.
      const out = atOnce(stt.text) ?? (await think(stt.text, () => take.current === mine));
      if (take.current !== mine) return;
      if (out) {
        st.set({ lastNote: out.ask ?? out.note, lastTiming: null, tick: useStore.getState().tick + 1 });
        landed(out.ok ? Haptics.NotificationFeedbackType.Success : Haptics.NotificationFeedbackType.Warning);
        return;
      }

      // Long talk, no connection, or speech kept on this phone: the app's own rules.
      const there = useStore.getState().addTo(stt.text, useStore.getState().currentNoteId());
      if (there) {
        st.set({ lastNote: `Added to ${useStore.getState().notes.find((n) => n.id === there)?.title}`, change: '', lastTiming: null, tick: useStore.getState().tick + 1 });
        landed(Haptics.NotificationFeedbackType.Success);
        return;
      }
      const cmd = parseAppCommand(stt.text);
      if (cmd) {
        const out = useStore.getState().perform(cmd);
        st.set({ lastNote: out.note, lastTiming: null, tick: useStore.getState().tick + 1 });
        landed(out.ok ? Haptics.NotificationFeedbackType.Success : Haptics.NotificationFeedbackType.Warning);
        return;
      }

      // Anything else is written into a note: the one on screen, or a fresh one.
      let now = useStore.getState();
      let noteId = now.currentNoteId();
      if (!noteId) {
        const fresh = now.addNote(now.currentFolder() ?? now.prefs.place);
        noteId = fresh.id;
        now.push({ name: 'note', id: fresh.id });
        now = useStore.getState();
      }
      const note = now.notes.find((n) => n.id === noteId)!;
      // A text note or a poem takes the words as they are; only lists go through the list brain.
      if (note.kind === 'text' || note.kind === 'poem') {
        const said = useStore.getState().say(noteId, stt.text);
        useStore.getState().nameSoon(noteId);
        st.set({ lastNote: said, lastTiming: { totalMs: stt.ms, source: 'code', sttMs: stt.ms } as any, tick: useStore.getState().tick + 1 });
        landed(Haptics.NotificationFeedbackType.Success);
        return;
      }
      const model = st.mode === 'device' && st.llmLoaded ? 'device' : 'cloud';
      const turn = await handleUtterance(stt.text, note.list, now.histories[noteId] ?? [], { sttMs: stt.ms, model });
      useStore.getState().commit(noteId, turn, turn.history);
      st.set({ tick: useStore.getState().tick + 1 });
      void logTurn(note.list, turn);
      landed(
        turn.result.rejected.length && !turn.result.applied.length
          ? Haptics.NotificationFeedbackType.Warning
          : Haptics.NotificationFeedbackType.Success,
      );
    } catch (e: any) {
      if (take.current !== mine) return;
      st.set({ error: String(e?.message ?? e), live: '' });
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Error);
      // No connection while talking into the New note button: stop, and say so on Home.
      if (useStore.getState().compose === 'hear' && useStore.getState().phase === 'listening') setTimeout(() => void finish(), 0);
    }
  }

  return (
    <Ctx.Provider value={{ permitted, ask, toggle, release: () => void stop(), listen, letGo, finish: () => void finish(), cancel, seek, askLetGo, askDone: () => void askDone(), askType, askCancel }}>
      {children}
    </Ctx.Provider>
  );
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
