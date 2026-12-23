import React, { useEffect, useState } from 'react';
import { View, Text, Pressable, StyleSheet } from 'react-native';
import { MODELS, DEFAULT_LLM, DEFAULT_STT, download, isDownloaded } from '../models/registry';
import { loadStt } from '../engine/stt';
import { loadLlm } from '../engine/llm';
import { useStore } from '../store';
import { colors, fonts } from './theme';

type Row = { id: string; label: string; mb: number; state: 'checking' | 'missing' | 'downloading' | 'ready' | 'loading' | 'loaded' | 'error'; progress: number; error?: string };

/** First launch: fetch the two models, load them, hand over to the list. */
export function Setup() {
  const specs = MODELS.filter((m) => m.id === DEFAULT_STT || m.id === DEFAULT_LLM);
  const [rows, setRows] = useState<Row[]>(specs.map((s) => ({ id: s.id, label: s.label, mb: Math.round(s.bytes / 1e6), state: 'checking', progress: 0 })));
  const [started, setStarted] = useState(false);
  const setPhase = useStore((s) => s.setPhase);
  const setLoaded = useStore((s) => s.setLoaded);

  const patch = (id: string, p: Partial<Row>) => setRows((rs) => rs.map((r) => (r.id === id ? { ...r, ...p } : r)));

  useEffect(() => {
    (async () => {
      for (const s of specs) patch(s.id, { state: (await isDownloaded(s)) ? 'ready' : 'missing' });
    })();
  }, []);

  const allReady = rows.every((r) => r.state === 'ready' || r.state === 'loaded' || r.state === 'loading');

  async function run() {
    setStarted(true);
    for (const s of specs) {
      const row = rows.find((r) => r.id === s.id)!;
      if (row.state === 'ready') continue;
      try {
        patch(s.id, { state: 'downloading', progress: 0 });
        await download(s, (f) => patch(s.id, { progress: f }));
        patch(s.id, { state: 'ready', progress: 1 });
      } catch (e: any) {
        patch(s.id, { state: 'error', error: String(e?.message ?? e) });
        setStarted(false);
        return;
      }
    }
    try {
      patch(DEFAULT_STT, { state: 'loading' });
      await loadStt();
      patch(DEFAULT_STT, { state: 'loaded' });
      setLoaded('stt', true);
      patch(DEFAULT_LLM, { state: 'loading' });
      await loadLlm();
      patch(DEFAULT_LLM, { state: 'loaded' });
      setLoaded('llm', true);
      setPhase('idle');
    } catch (e: any) {
      const id = rows.find((r) => r.state === 'loading')?.id ?? DEFAULT_LLM;
      patch(id, { state: 'error', error: String(e?.message ?? e) });
      setStarted(false);
    }
  }

  useEffect(() => {
    // models already on disk: load without asking
    if (!started && rows.length && rows.every((r) => r.state === 'ready')) void run();
  }, [rows]);

  return (
    <View style={styles.wrap}>
      <Text style={styles.title}>Chilp</Text>
      <Text style={styles.sub}>Everything runs on this phone. Two downloads, once.</Text>
      {rows.map((r) => (
        <View key={r.id} style={styles.row}>
          <Text style={styles.label}>{r.label}</Text>
          <Text style={styles.meta}>
            {r.state === 'checking' && 'checking'}
            {r.state === 'missing' && `${r.mb} MB`}
            {r.state === 'downloading' && `${Math.round(r.progress * 100)}% of ${r.mb} MB`}
            {r.state === 'ready' && 'on phone'}
            {r.state === 'loading' && 'loading into memory'}
            {r.state === 'loaded' && 'ready'}
            {r.state === 'error' && `failed: ${r.error}`}
          </Text>
          <View style={styles.bar}><View style={[styles.fill, { width: `${Math.round((r.state === 'ready' || r.state === 'loaded' || r.state === 'loading' ? 1 : r.progress) * 100)}%` }]} /></View>
        </View>
      ))}
      {!started && !allReady && (
        <Pressable onPress={run} style={styles.btn}><Text style={styles.btnText}>Download on Wi-Fi</Text></Pressable>
      )}
      {!started && rows.some((r) => r.state === 'error') && (
        <Pressable onPress={run} style={styles.btn}><Text style={styles.btnText}>Try again</Text></Pressable>
      )}
    </View>
  );
}

const styles = StyleSheet.create({
  wrap: { flex: 1, backgroundColor: colors.paper, padding: 28, paddingTop: 80 },
  title: { fontSize: 40, fontFamily: fonts.serif, color: colors.ink },
  sub: { fontSize: 16, color: colors.inkSoft, marginTop: 8, marginBottom: 36, fontFamily: fonts.sans },
  row: { marginBottom: 24 },
  label: { fontSize: 17, color: colors.ink, fontFamily: fonts.sans },
  meta: { fontSize: 14, color: colors.inkSoft, marginTop: 4, fontFamily: fonts.mono },
  bar: { height: 3, backgroundColor: colors.rule, marginTop: 10 },
  fill: { height: 3, backgroundColor: colors.ink },
  btn: { marginTop: 24, borderWidth: 1.5, borderColor: colors.ink, paddingVertical: 14, alignItems: 'center' },
  btnText: { fontSize: 16, color: colors.ink, fontFamily: fonts.sans },
});
