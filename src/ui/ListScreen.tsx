import React, { useEffect, useRef, useState } from 'react';
import { View, Text, Pressable, StyleSheet, ScrollView, Share, Alert } from 'react-native';
import * as Haptics from 'expo-haptics';
import { useAudioStream, requestRecordingPermissionsAsync, setAudioModeAsync } from 'expo-audio';
import { useStore } from '../store';
import { joinPcm, transcribe } from '../engine/stt';
import { handleUtterance } from '../engine/pipeline';
import { logTurn, readLog, clearLog } from '../log';
import { SECTION_ORDER } from '../core/sections';
import { colors, fonts } from './theme';
import type { Item } from '../core/types';

const RATE = 16000;

export function ListScreen() {
  const list = useStore((s) => s.list);
  const history = useStore((s) => s.history);
  const phase = useStore((s) => s.phase);
  const transcript = useStore((s) => s.transcript);
  const timing = useStore((s) => s.lastTiming);
  const note = useStore((s) => s.lastNote);
  const turns = useStore((s) => s.turns);
  const llmLoaded = useStore((s) => s.llmLoaded);
  const { setPhase, setTranscript, commit, reset } = useStore.getState();

  const chunks = useRef<ArrayBuffer[]>([]);
  const [permitted, setPermitted] = useState(false);
  const [error, setError] = useState('');

  const { stream } = useAudioStream({
    sampleRate: RATE,
    channels: 1,
    encoding: 'int16',
    onBuffer: (b) => { chunks.current.push(b.data); },
  });

  useEffect(() => {
    (async () => {
      const p = await requestRecordingPermissionsAsync();
      setPermitted(p.granted);
      await setAudioModeAsync({ allowsRecording: true, playsInSilentMode: true }).catch(() => {});
    })();
  }, []);

  async function onPressIn() {
    if (phase !== 'idle' || !permitted) return;
    setError('');
    chunks.current = [];
    setTranscript('');
    try {
      await stream.start();
      setPhase('listening');
      await Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light);
    } catch (e: any) {
      setError(`mic: ${e?.message ?? e}`);
    }
  }

  async function onPressOut() {
    if (phase !== 'listening') return;
    stream.stop();
    const actualRate = stream.sampleRate || RATE;
    setPhase('transcribing');
    try {
      let pcm = joinPcm(chunks.current);
      if (actualRate !== RATE) pcm = resample(pcm, actualRate, RATE);
      if (pcm.byteLength < RATE * 2 * 0.3) { // under 300 ms of audio
        setPhase('idle');
        return;
      }
      const stt = await transcribe(pcm);
      setTranscript(stt.text);
      if (!stt.text) { setPhase('idle'); return; }
      setPhase('thinking');
      const before = useStore.getState().list;
      const turn = await handleUtterance(stt.text, before, history, { sttMs: stt.ms, modelEnabled: llmLoaded });
      commit(turn, turn.history);
      await logTurn(before, turn);
      await Haptics.notificationAsync(
        turn.result.rejected.length && !turn.result.applied.length
          ? Haptics.NotificationFeedbackType.Warning
          : Haptics.NotificationFeedbackType.Success,
      );
    } catch (e: any) {
      setError(String(e?.message ?? e));
    } finally {
      setPhase('idle');
    }
  }

  async function shareLog() {
    const text = await readLog();
    if (!text) { Alert.alert('No sessions logged yet'); return; }
    await Share.share({ message: text, title: 'chilp sessions.jsonl' });
  }

  function confirmReset() {
    Alert.alert('Clear list and log?', 'This cannot be undone.', [
      { text: 'Cancel', style: 'cancel' },
      { text: 'Clear', style: 'destructive', onPress: () => { reset(); void clearLog(); } },
    ]);
  }

  const groups = list.grouped ? groupBy(list.items) : [{ title: '', items: list.items }];

  return (
    <View style={styles.wrap}>
      <View style={styles.header}>
        <Text style={styles.title}>{list.title}</Text>
        <View style={styles.headerBtns}>
          <Pressable onPress={shareLog} hitSlop={12}><Text style={styles.headerBtn}>log</Text></Pressable>
          <Pressable onPress={confirmReset} hitSlop={12}><Text style={styles.headerBtn}>clear</Text></Pressable>
        </View>
      </View>

      <ScrollView style={styles.page} contentContainerStyle={{ paddingBottom: 40 }}>
        {list.items.length === 0 && (
          <Text style={styles.empty}>Hold the button and say what you need.{'\n'}"milk, eggs, bananas and bread"</Text>
        )}
        {groups.map((g) => (
          <View key={g.title || 'all'}>
            {!!g.title && <Text style={styles.section}>{g.title}</Text>}
            {g.items.map((i) => (
              <View key={i.id} style={styles.line}>
                <Text style={[styles.box, i.checked && styles.boxDone]}>{i.checked ? '☑' : '☐'}</Text>
                <Text style={[styles.item, i.checked && styles.itemDone]}>
                  {i.name}{i.qty ? <Text style={styles.qty}>  {i.qty}</Text> : null}
                </Text>
              </View>
            ))}
          </View>
        ))}
      </ScrollView>

      <View style={styles.strip}>
        <Text style={styles.transcript} numberOfLines={2}>
          {phase === 'listening' ? 'listening…' : phase === 'transcribing' ? 'hearing…' : phase === 'thinking' ? 'editing…' : transcript || ' '}
        </Text>
        <Text style={styles.meta} numberOfLines={2}>
          {error ? error : note ? note : timing ? fmt(timing) : llmLoaded ? 'models ready' : 'speech ready, model loading'}
          {turns ? `   · ${turns} turns` : ''}
        </Text>
      </View>

      <Pressable
        onPressIn={onPressIn}
        onPressOut={onPressOut}
        disabled={!permitted || (phase !== 'idle' && phase !== 'listening')}
        style={({ pressed }) => [styles.talk, (pressed || phase === 'listening') && styles.talkDown, !permitted && styles.talkOff]}
      >
        <Text style={[styles.talkText, phase === 'listening' && styles.talkTextDown]}>
          {!permitted ? 'allow microphone' : phase === 'listening' ? 'release when done' : phase === 'idle' ? 'hold to talk' : '…'}
        </Text>
      </Pressable>
    </View>
  );
}

function groupBy(items: Item[]): { title: string; items: Item[] }[] {
  const map = new Map<string, Item[]>();
  for (const i of items) {
    const k = i.section ?? 'Other';
    if (!map.has(k)) map.set(k, []);
    map.get(k)!.push(i);
  }
  return SECTION_ORDER.filter((s) => map.has(s)).map((s) => ({ title: s, items: map.get(s)! }));
}

function fmt(t: NonNullable<ReturnType<typeof useStore.getState>['lastTiming']>): string {
  const parts = [`${t.totalMs} ms total`, `${t.source}`];
  if (t.sttMs != null) parts.push(`stt ${t.sttMs}`);
  if (t.prefillMs != null) parts.push(`prefill ${Math.round(t.prefillMs)}`);
  if (t.decodeMs != null) parts.push(`decode ${Math.round(t.decodeMs)}`);
  if (t.outputTokens != null) parts.push(`${t.outputTokens} tok`);
  return parts.join(' · ');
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

const styles = StyleSheet.create({
  wrap: { flex: 1, backgroundColor: colors.paper },
  header: { paddingTop: 64, paddingHorizontal: 24, paddingBottom: 8, flexDirection: 'row', alignItems: 'flex-end', justifyContent: 'space-between', borderBottomWidth: 1, borderColor: colors.rule },
  title: { fontSize: 28, fontFamily: fonts.serif, color: colors.ink },
  headerBtns: { flexDirection: 'row', gap: 18 },
  headerBtn: { fontSize: 14, color: colors.inkSoft, fontFamily: fonts.mono },
  page: { flex: 1, paddingHorizontal: 24, paddingTop: 12 },
  empty: { color: colors.inkSoft, fontSize: 17, lineHeight: 26, fontFamily: fonts.serif, marginTop: 40 },
  section: { marginTop: 18, marginBottom: 4, fontSize: 12, letterSpacing: 1.2, textTransform: 'uppercase', color: colors.inkSoft, fontFamily: fonts.mono },
  line: { flexDirection: 'row', alignItems: 'center', paddingVertical: 9, borderBottomWidth: 1, borderColor: colors.rule },
  box: { width: 28, fontSize: 18, color: colors.ink },
  boxDone: { color: colors.done },
  item: { fontSize: 20, color: colors.ink, fontFamily: fonts.serif, flex: 1 },
  itemDone: { color: colors.done, textDecorationLine: 'line-through' },
  qty: { fontSize: 14, color: colors.inkSoft, fontFamily: fonts.mono },
  strip: { paddingHorizontal: 24, paddingVertical: 10, borderTopWidth: 1, borderColor: colors.rule, minHeight: 64 },
  transcript: { fontSize: 15, color: colors.ink, fontFamily: fonts.sans },
  meta: { fontSize: 12, color: colors.inkSoft, marginTop: 4, fontFamily: fonts.mono },
  talk: { margin: 20, marginTop: 8, height: 84, borderRadius: 42, borderWidth: 2, borderColor: colors.ink, alignItems: 'center', justifyContent: 'center', backgroundColor: colors.paper },
  talkDown: { backgroundColor: colors.ink },
  talkOff: { opacity: 0.4 },
  talkText: { fontSize: 18, color: colors.ink, fontFamily: fonts.sans, letterSpacing: 0.5 },
  talkTextDown: { color: colors.paper },
});
