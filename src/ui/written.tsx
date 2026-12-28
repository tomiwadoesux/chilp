import React, { useEffect, useRef, useState } from 'react';
import { Animated, Easing, Pressable, StyleSheet, Text, TextInput, View } from 'react-native';
import * as Haptics from 'expo-haptics';
import { colors, fonts } from './theme';
import { useStore } from '../store';
import { blocksOf, type Block, type Span } from '../core/format';
import { calm, Icon } from './parts';

const MARK = '#DDE2EE', EDGE = '#D5D0C4';

/** A run of words with its looks. Only what can be tapped is blue, and a link is told by its line. */
function Words({ spans, size, line, bold, dim, italic }: { spans: Span[]; size: number; line: number; bold?: boolean; dim?: boolean; italic?: boolean }) {
  return (
    <Text style={{ fontFamily: italic ? fonts.serifItalic : bold ? fonts.serifBold : fonts.serif, fontSize: size, lineHeight: line, color: dim ? colors.inkSoft : colors.text, textDecorationLine: dim ? 'line-through' : 'none' }}>
      {spans.map((s, i) => (
        <Text key={i} onPress={s.link ? () => open(s.t) : undefined} accessibilityRole={s.link ? 'link' : undefined} style={{
          fontFamily: s.b || bold ? fonts.serifBold : s.i || italic ? fonts.serifItalic : fonts.serif,
          textDecorationLine: s.s || dim ? (s.u ? 'underline line-through' : 'line-through') : s.u || s.link ? 'underline' : 'none',
          backgroundColor: s.h ? MARK : undefined, color: s.link ? colors.ink : undefined,
        }}>{s.t}</Text>
      ))}
    </Text>
  );
}
function open(title: string) {
  const s = useStore.getState(), n = s.notes.find((x) => x.title === title);
  if (n) { void Haptics.selectionAsync(); s.push({ name: 'note', id: n.id }); }
}

/** A written note as it is laid out: one left edge, a blank line between parts, and nothing louder than the words. */
export function Written({ id, body, scale }: { id: string; body: string; scale: number }) {
  const S = 19 * scale, L = 26 * scale;
  const touch = (at: number, soft: boolean) => { if (!soft || useStore.getState().prefs.tick) void Haptics.selectionAsync(); useStore.getState().touchBody(id, at); };
  return (
    <>
      {blocksOf(body).map((b) => {
        const key = `${b.at}:${b.k}`;
        switch (b.k) {
          case 'gap': return <View key={key} style={{ height: L }} />;
          case 'p': return <Words key={key} spans={b.spans} size={S} line={L} />;
          case 'mono': return <Text key={key} style={{ fontFamily: 'monospace', fontSize: 15 * scale, lineHeight: L, color: colors.text }}>{b.spans.map((s) => s.t).join('')}</Text>;
          case 'quote': return <View key={key} style={{ marginVertical: 8, paddingLeft: 14, borderLeftWidth: 3, borderColor: EDGE }}><Words spans={b.spans} size={S} line={L} /></View>;
          case 'h1': case 'h2': {
            const big = b.k === 'h1', head = <Words spans={b.spans} size={(big ? 23 : 19) * scale} line={(big ? 29 : 26) * scale} bold />;
            // The arrow shows only when there is something folded away. Holding a heading folds it.
            return (
              <Pressable key={key} onPress={b.folded ? () => touch(b.at, false) : undefined} onLongPress={() => touch(b.at, false)} accessibilityRole="header" accessibilityLabel={`${b.spans.map((s) => s.t).join('')}${b.folded ? `, ${b.hidden} line${b.hidden === 1 ? '' : 's'}, folded` : ''}`} style={{ flexDirection: 'row', alignItems: 'center', gap: 6 }}>
                <View style={{ flexShrink: 1 }}>{head}</View>
                {b.folded && <Icon name="chevR" size={16 * scale} width={2.4} color={colors.ink} />}
              </Pressable>
            );
          }
          case 'check': return (
            <Pressable key={key} onPress={() => touch(b.at, true)} accessibilityRole="checkbox" accessibilityState={{ checked: b.on }} accessibilityLabel={b.spans.map((s) => s.t).join('')} style={{ flexDirection: 'row', gap: 12, minHeight: 32 * scale, paddingVertical: 3 * scale, paddingLeft: b.deep * 26 }}>
              <View style={{ width: 20 * scale, height: 20 * scale, marginTop: 3 * scale, borderRadius: 10 * scale, borderWidth: b.on ? 0 : 1.5, borderColor: colors.ink, backgroundColor: b.on ? colors.ink : 'transparent', alignItems: 'center', justifyContent: 'center' }}>{b.on && <Icon name="check" size={12 * scale} width={3} color={colors.paper} />}</View>
              <View style={{ flex: 1 }}><Words spans={b.spans} size={S} line={L} dim={b.on} /></View>
            </Pressable>
          );
          case 'dot': case 'dash': case 'num': return (
            <View key={key} style={{ flexDirection: 'row', gap: 8, paddingLeft: b.deep * 26 }}>
              <Text style={{ width: 20 * scale, textAlign: b.k === 'num' ? 'right' : 'center', fontFamily: fonts.serif, fontSize: S, lineHeight: L, color: colors.text }}>{b.k === 'dot' ? '•' : b.k === 'dash' ? '–' : `${b.n}.`}</Text>
              <View style={{ flex: 1 }}><Words spans={b.spans} size={S} line={L} /></View>
            </View>
          );
          case 'table': return <Table key={key} table={b} scale={scale} />;
        }
      })}
    </>
  );
}

/** Thin grey lines and a bold first row. A row that has just been said glows for a moment. */
export function Table({ table: t, scale = 1, faded }: { table: Extract<Block, { k: 'table' }>; scale?: number; faded?: number }) {
  const n = Math.max(t.head.length, ...t.rows.map((r) => r.length));
  const longest = Array.from({ length: n }, (_, i) => Math.max(4, ...[t.head, ...t.rows].map((r) => (r[i] ?? '').length)));
  // Every column is at least as wide as its longest word, so no word is ever cut.
  const words = Array.from({ length: n }, (_, i) => Math.max(...[t.head, ...t.rows].flatMap((r) => (r[i] ?? '').split(/\s+/).map((w) => w.length))));
  const least = words.map((w) => 19 + 9 * scale * Math.min(14, w));
  // What is left over goes to the columns that have more than one word to a cell.
  const share = longest.map((k, i) => Math.max(0, Math.min(k, 40) - Math.min(words[i], 40)) + 0.5);
  const seen = useRef(t.rows.length);
  const fresh = t.rows.length > seen.current ? t.rows.length - 1 : -1;
  useEffect(() => { seen.current = t.rows.length; }, [t.rows.length]);
  const row = (cells: string[], i: number) => (
    <View key={i} style={{ flexDirection: 'row', borderTopWidth: i > 0 ? 1 : 0, borderColor: EDGE, opacity: faded === i ? 0.4 : 1 }}>
      {i === fresh + 1 && fresh >= 0 && <Glow />}
      {share.map((f, c) => (
        <View key={c} style={{ flexGrow: f, flexShrink: 1, flexBasis: least[c], paddingHorizontal: 9, paddingTop: 8, paddingBottom: 9, borderLeftWidth: c ? 1 : 0, borderColor: EDGE }}>
          <Text style={{ fontFamily: i === 0 ? fonts.serifBold : fonts.serif, fontSize: 16 * scale, lineHeight: 21 * scale, color: colors.text }}>{cells[c] ?? ''}</Text>
        </View>
      ))}
    </View>
  );
  const headed = t.head.some(Boolean);
  return (
    <View style={{ borderWidth: 1, borderColor: EDGE, borderRadius: 8, overflow: 'hidden', marginVertical: 4 }}>
      {headed && row(t.head, 0)}
      {t.rows.map((r, i) => row(r, headed ? i + 1 : i + 1))}
    </View>
  );
}
function Glow() {
  const v = useRef(new Animated.Value(0.14)).current;
  useEffect(() => { Animated.timing(v, { toValue: 0, duration: 1500, easing: Easing.out(Easing.quad), useNativeDriver: true }).start(); }, []);
  return <Animated.View pointerEvents="none" style={[StyleSheet.absoluteFill, { backgroundColor: colors.ink, opacity: v }]} />;
}

/** The title. While one is being thought of it breathes in grey, then the words come up. A tap changes it, and one the person chose stays. */
export function Title({ id, title }: { id: string; title: string }) {
  const naming = useStore((s) => s.naming.includes(id));
  const [draft, setDraft] = useState<string | null>(null);
  const v = useRef(new Animated.Value(1)).current;
  const first = useRef(title);
  useEffect(() => {
    if (naming && !calm) {
      const beat = Animated.loop(Animated.sequence([Animated.timing(v, { toValue: 0.3, duration: 520, easing: Easing.inOut(Easing.quad), useNativeDriver: true }), Animated.timing(v, { toValue: 0.55, duration: 520, easing: Easing.inOut(Easing.quad), useNativeDriver: true })]));
      beat.start();
      return () => beat.stop();
    }
    if (first.current !== title) { first.current = title; v.setValue(0); }
    Animated.timing(v, { toValue: 1, duration: 420, easing: Easing.out(Easing.cubic), useNativeDriver: true }).start();
  }, [naming, title]);
  const look = { fontFamily: fonts.serifBold, fontSize: 28, lineHeight: 34, color: colors.text, includeFontPadding: false } as const;
  const save = () => { if (draft !== null && draft.trim() && draft.trim() !== title) useStore.getState().setTitle(id, draft); setDraft(null); };
  if (draft !== null) return <TextInput value={draft} onChangeText={setDraft} autoFocus selectTextOnFocus maxLength={80} returnKeyType="done" onSubmitEditing={save} onBlur={save} accessibilityLabel="Title" style={[look, { padding: 0, margin: 0, minHeight: 34 }]} />;
  return (
    <Pressable onPress={() => { void Haptics.selectionAsync(); setDraft(title); }} accessibilityRole="header" accessibilityLabel={title} accessibilityHint="Double tap to change it">
      <Animated.Text style={[look, { opacity: v, transform: [{ translateY: v.interpolate({ inputRange: [0, 0.3, 1], outputRange: [calm ? 0 : 6, 0, 0] }) }] }]}>{title}</Animated.Text>
    </Pressable>
  );
}

const SAY: [string, string, object?][] = [
  ['Heading', '“New heading, food”', { fontFamily: fonts.serifBold, fontSize: 21 }], ['Subheading', '“Smaller heading, drinks”', { fontFamily: fonts.serifBold }], ['Bold', '“Make Friday bold”', { fontFamily: fonts.serifBold }], ['Italic', '“Italic on maybe”', { fontFamily: fonts.serifItalic }],
  ['Underline', '“Underline passport”', { textDecorationLine: 'underline' }], ['Crossed out', '“Cross out Tuesday”', { textDecorationLine: 'line-through' }], ['Highlight', '“Highlight the date”', { backgroundColor: MARK }], ['Quote', '“Quote that”', { paddingLeft: 10, borderLeftWidth: 3, borderColor: EDGE }],
  ['Checklist', '“Make these a checklist”'], ['1. Numbers', '“Number these”'], ['• Points', '“Make these points”'], ['Table', '“Put these in a table”'], ['Fold away', '“Fold the old set list”'],
];
/** Each format, looking like itself, with what to say for it. */
export function JustSay() {
  return (
    <>
      <Text style={{ fontFamily: fonts.serifBold, fontSize: 26, lineHeight: 32, color: colors.text, marginHorizontal: 4 }}>Just say it</Text>
      <Text style={{ fontFamily: fonts.sans, fontSize: 13, color: colors.inkSoft, marginHorizontal: 4, marginTop: 2, marginBottom: 12 }}>Hold the button and talk. No menus to learn.</Text>
      <View style={{ borderRadius: 22, backgroundColor: colors.card, paddingHorizontal: 16, paddingVertical: 2 }}>
        {SAY.map(([a, b, look], i) => (
          <View key={a} style={{ minHeight: 44, flexDirection: 'row', alignItems: 'center', borderTopWidth: i ? 1 : 0, borderColor: '#E9E6DE' }}>
            <View style={{ width: 134, alignItems: 'flex-start' }}><View style={a === 'Quote' ? look : undefined}><Text style={[{ fontFamily: fonts.serif, fontSize: 18, lineHeight: 26, color: colors.text }, a === 'Quote' ? null : look]}>{a}</Text></View></View>
            <Text style={{ flex: 1, fontFamily: fonts.sans, fontSize: 15, lineHeight: 20, color: colors.inkSoft }}>{b}</Text>
          </View>
        ))}
      </View>
    </>
  );
}
