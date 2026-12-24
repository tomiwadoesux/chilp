import React, { useEffect, useState } from 'react';
import { View, Text, Pressable, StyleSheet, Image } from 'react-native';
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
    let stage = DEFAULT_STT;
    try {
      patch(DEFAULT_STT, { state: 'loading' });
      await loadStt();
      patch(DEFAULT_STT, { state: 'loaded' });
      setLoaded('stt', true);
      stage = DEFAULT_LLM;
      patch(DEFAULT_LLM, { state: 'loading' });
      await loadLlm();
      patch(DEFAULT_LLM, { state: 'loaded' });
      setLoaded('llm', true);
      setPhase('idle');
    } catch (e: any) {
      patch(stage, { state: 'error', error: String(e?.message ?? e) });
      setStarted(false);
    }
  }

  useEffect(() => {
    // models already on disk: load without asking
    if (!started && rows.length && rows.every((r) => r.state === 'ready')) void run();
  }, [rows]);

  const total = rows.reduce((n, r) => n + r.mb, 0);
  const got = rows.reduce((n, r) => n + r.mb * (r.state === 'ready' || r.state === 'loaded' || r.state === 'loading' ? 1 : r.state === 'downloading' ? r.progress : 0), 0);
  const pct = total ? Math.round((got / total) * 100) : 0;
  const failed = rows.find((r) => r.state === 'error');
  const loading = rows.some((r) => r.state === 'loading');
  const gb = (mb: number) => (mb >= 1000 ? `${(mb / 1000).toFixed(1)} GB` : `${Math.round(mb)} MB`);

  return (
    <View style={styles.wrap}>
      <Text style={styles.brand}>Xchilp</Text>
      <Image source={require('../../brand/satellite.png')} style={styles.art} resizeMode="contain" accessible={false} />
      <Text style={styles.title}>Getting ready</Text>
      <Text style={styles.sub}>
        {failed ? `Something went wrong: ${failed.error}` : 'Downloading the speech and language models. This only happens once.'}
      </Text>
      <View style={styles.bar}><View style={[styles.fill, { width: `${pct}%` }]} /></View>
      <Text style={styles.meta}>
        {loading ? 'Loading into memory' : started ? `${pct}% · ${gb(got)} of ${gb(total)}` : `${gb(total)}, once`}
      </Text>
      {!started && (!allReady || !!failed) && (
        <Pressable onPress={run} style={styles.btn}>
          <Text style={styles.btnText}>{failed ? 'Try again' : 'Download on Wi-Fi'}</Text>
        </Pressable>
      )}
      <Text style={styles.foot}>Keep Xchilp open while this finishes.</Text>
    </View>
  );
}

const styles = StyleSheet.create({
  wrap: { flex: 1, backgroundColor: colors.paper, paddingHorizontal: 30, paddingTop: 54, paddingBottom: 34, alignItems: 'center' },
  brand: { fontSize: 19, fontFamily: fonts.serifBold, color: colors.ink },
  art: { flex: 1, width: '100%', marginVertical: 16 },
  title: { fontSize: 38, lineHeight: 42, fontFamily: fonts.serifBold, color: colors.ink, textAlign: 'center' },
  sub: { fontSize: 16, lineHeight: 24, color: colors.inkSoft, marginTop: 12, marginBottom: 22, textAlign: 'center', maxWidth: 300, fontFamily: fonts.sans },
  bar: { height: 4, width: 220, borderRadius: 2, backgroundColor: 'rgba(25,56,130,0.16)', overflow: 'hidden' },
  fill: { height: 4, backgroundColor: colors.ink },
  meta: { fontSize: 13, color: colors.inkSoft, marginTop: 10, fontFamily: fonts.sans },
  btn: { marginTop: 22, height: 54, paddingHorizontal: 38, borderRadius: 27, backgroundColor: colors.ink, alignItems: 'center', justifyContent: 'center' },
  btnText: { fontSize: 16, color: colors.paper, fontFamily: fonts.sansBold },
  foot: { fontSize: 12.5, color: colors.inkSoft, marginTop: 14, fontFamily: fonts.sans, textAlign: 'center' },
});
