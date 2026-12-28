import React, { useEffect, useMemo, useRef, useState } from 'react';
import { Keyboard, Pressable, ScrollView, StyleSheet, Text, TextInput, View } from 'react-native';
import { colors, fonts } from './theme';
import { useStore, isWritten, linesOf, shortWhen, type Note } from '../store';
import { findScore, findWords, sameWord } from '../core/find';
import { ComposeHost } from './compose';
import { BackChip, BOTTOM, BottomFade, Icon, Press, Rise, SoftTop, spotOf, TOP, TopBar, useKeyboard } from './parts';

const MARK = '#DDE2EE', HINT = '#8B867C';

/** The answers: what was asked stays at the top, the note that answers best is a page, and the others are lines under it.
 *  The same button asks again, and the field is there for typing. */
export function SearchScreen() {
  const kb = useKeyboard();
  const notes = useStore((s) => s.notes);
  const pop = useStore((s) => s.pop);
  const asked = useStore((s) => s.searchQuery);
  const [said, setSaid] = useState(asked);
  const [typed, setTyped] = useState(() => findWords(asked).join(' '));
  const field = useRef<React.ComponentRef<typeof TextInput>>(null);
  // Asked again: the new words take the place of the old ones.
  useEffect(() => { setSaid(asked); setTyped(findWords(asked).join(' ')); }, [asked]);
  useEffect(() => {
    if (!useStore.getState().wantsKeyboard) return;
    useStore.getState().set({ wantsKeyboard: false });
    const t = setTimeout(() => field.current?.focus(), 160);
    return () => clearTimeout(t);
  }, [asked]);
  const words = useMemo(() => (typed.trim() ? findWords(typed) : []), [typed]);
  const hits = useMemo(() => notes
    .map((n) => ({ n, score: findScore(n.title, linesOf(n), words) }))
    .filter((h) => h.score > 0)
    .sort((a, b) => b.score - a.score || b.n.updatedAt - a.n.updatedAt)
    .slice(0, 30), [notes, words]);
  const type = (t: string) => { setTyped(t); setSaid(''); };
  return (
    <ComposeHost search>
      <SoftTop>
        <ScrollView keyboardShouldPersistTaps="handled" keyboardDismissMode="on-drag" showsVerticalScrollIndicator={false} contentContainerStyle={{ paddingTop: TOP + 53, paddingHorizontal: 20, paddingBottom: (kb > 0 ? kb + 70 : 130) + BOTTOM }}>
          {words.length > 0 && (
            <View style={{ flexDirection: 'row', alignItems: 'center', gap: 6, paddingHorizontal: 4, height: 18, marginBottom: 6 }}>
              <Icon name="search" size={13} color={colors.inkSoft} width={2.2} />
              <Text style={{ fontFamily: fonts.sans, fontSize: 13, color: colors.inkSoft }}>{hits.length ? `${hits.length} note${hits.length === 1 ? '' : 's'}` : 'No notes'}</Text>
            </View>
          )}
          <Text style={{ fontFamily: fonts.serif, fontSize: 26, lineHeight: 32, letterSpacing: -0.2, color: words.length ? colors.text : '#A9A498', paddingHorizontal: 4, marginBottom: 16 }}>{words.length ? said || typed : 'What are you looking for?'}</Text>
          {words.length > 0 && !hits.length && <Text style={{ fontFamily: fonts.sans, fontSize: 15, lineHeight: 21, color: colors.inkSoft, paddingHorizontal: 4 }}>Nothing with {words.map((w) => `“${w}”`).join(' or ')} in it yet.</Text>}
          {hits.map((h, i) => <Rise key={h.n.id + (i ? '' : ':best')} order={i + 1}><Found note={h.n} asked={words} best={i === 0} /></Rise>)}
        </ScrollView>
      </SoftTop>
      <BottomFade solid={kb > 0 ? kb + 50 : undefined} />
      <View pointerEvents="box-none" style={{ position: 'absolute', left: 16, right: kb > 0 ? 16 : 82, bottom: kb > 0 ? kb + 10 : BOTTOM + 6 }}>
        <Pressable accessible={false} onPress={() => field.current?.focus()} style={{ height: 44, borderRadius: 22, flexDirection: 'row', alignItems: 'center', gap: 10, paddingLeft: 16, paddingRight: 10, backgroundColor: 'rgba(253,252,249,0.96)', borderWidth: StyleSheet.hairlineWidth, borderColor: 'rgba(22,24,29,0.12)' }}>
          <Icon name="search" size={18} />
          <TextInput ref={field} value={typed} onChangeText={type} placeholder="Search anything" placeholderTextColor={colors.inkSoft} accessibilityLabel="Search anything" autoCorrect={false} returnKeyType="search" style={{ flex: 1, height: 44, padding: 0, fontFamily: fonts.sans, fontSize: 16, color: colors.text }} />
          {!!typed && (
            <Press onPress={() => { type(''); field.current?.focus(); }} label="Clear search" scale={0.9} style={{ width: 24, height: 24, borderRadius: 12, backgroundColor: 'rgba(22,24,29,0.1)', alignItems: 'center', justifyContent: 'center' }}>
              <Icon name="x" size={12} width={3} color={colors.inkSoft} />
            </Press>
          )}
        </Pressable>
      </View>
      <TopBar left={<BackChip onPress={() => { Keyboard.dismiss(); pop(); }} />} />
    </ComposeHost>
  );
}

function Found({ note: n, asked, best }: { note: Note; asked: string[]; best: boolean }) {
  const card = useRef<React.ComponentRef<typeof View>>(null);
  const open = () => { Keyboard.dismiss(); spotOf(card.current, (from) => useStore.getState().push({ name: 'note', id: n.id, from })); };
  const place = (
    <View style={{ flexDirection: 'row', alignItems: 'center', gap: 4, marginTop: best ? 10 : 6 }}>
      <Icon name="stack" size={13} color={colors.inkSoft} />
      <Text style={{ fontFamily: fonts.sans, fontSize: 13, color: colors.inkSoft }}>{n.folder}</Text>
    </View>
  );
  const day = <Text style={{ fontFamily: fonts.sans, fontSize: 13, color: colors.inkSoft }}>{shortWhen(n.updatedAt)}</Text>;
  return (
    <Press onPress={open} label={`${n.title}, ${n.folder}, ${shortWhen(n.updatedAt)}`} scale={0.985}>
      <View ref={card} collapsable={false} style={best
        ? { borderRadius: 6, borderWidth: 1, borderColor: colors.rule, backgroundColor: colors.card, paddingHorizontal: 18, paddingTop: 16, paddingBottom: 15, marginBottom: 20, elevation: 2, shadowColor: colors.ink }
        : { borderTopWidth: 1, borderColor: colors.rule, paddingTop: 15, paddingBottom: 16 }}>
        <View style={{ flexDirection: 'row', alignItems: 'baseline', gap: 12, marginBottom: best ? 8 : 4 }}>
          <Text numberOfLines={best ? 2 : 1} style={[{ flex: 1, color: colors.text }, best ? { fontFamily: fonts.serifBold, fontSize: 22, lineHeight: 27 } : { fontFamily: fonts.sansBold, fontSize: 16, lineHeight: 21 }]}>{n.title}</Text>
          {day}
        </View>
        <Passage note={n} asked={asked} around={best} />
        {place}
      </View>
    </Press>
  );
}

/** The line that answers, with the word marked. Around it, in grey, the lines before and after. */
function Passage({ note: n, asked, around }: { note: Note; asked: string[]; around: boolean }) {
  const lines = linesOf(n), gap = isWritten(n) ? (n.kind === 'poem' ? ' / ' : ' ') : ', ';
  const at = lines.findIndex((l) => l.split(/\s+/).some((w) => sameWord(w, asked)));
  const text = { fontFamily: fonts.serif, fontSize: 18, lineHeight: around ? 27 : 26 } as const;
  if (at < 0) return <Text numberOfLines={around ? 5 : 3} style={[text, { color: HINT }]}>{lines.slice(0, 4).join(gap) || 'Empty'}</Text>;
  return (
    <Text numberOfLines={around ? 5 : 3} style={[text, { color: HINT }]}>
      {around && at > 0 ? lines[at - 1] + gap : ''}
      <Text style={{ color: colors.text }}>{lines[at].split(/\s+/).map((w, i) => <React.Fragment key={i}>{i ? ' ' : ''}{sameWord(w, asked) ? <Text style={{ backgroundColor: MARK }}>{w}</Text> : w}</React.Fragment>)}</Text>
      {around && at + 1 < lines.length ? gap + lines[at + 1] : ''}
    </Text>
  );
}
