import React, { useEffect, useRef } from 'react';
import { ScrollView, StyleSheet, Text, View } from 'react-native';
import { LinearGradient } from 'expo-linear-gradient';
import * as Haptics from 'expo-haptics';
import { colors, fonts } from './theme';
import { useStore, shortWhen, paragraphs, poemLines, type Note } from '../store';
import { Press, spotOf, TickBox } from './parts';
import { Soft, softLive } from './bloom';

/** Tap opens the note. In edit mode a tap ticks its box instead. */
function useNote(n: Note) {
  const spot = useRef<React.ComponentRef<typeof View>>(null);
  const editing = useStore((s) => s.editing);
  const on = useStore((s) => s.editing && s.selected.includes(n.id));
  const press = () => {
    const st = useStore.getState();
    if (st.editing) { void Haptics.selectionAsync(); st.toggleSelected(n.id); } else spotOf(spot.current, (from) => st.push({ name: 'note', id: n.id, from }));
  };
  return { spot, editing, on, press, label: `${n.title}, ${shortWhen(n.updatedAt)}${on ? ', selected' : ''}` };
}

/** Pinned notes, one plain line each: the title, and the day it last changed. */
export function PinnedRows({ notes }: { notes: Note[] }) {
  return <View>{notes.map((n, i) => <PinnedRow key={n.id} note={n} last={i === notes.length - 1} />)}</View>;
}

function PinnedRow({ note: n, last }: { note: Note; last: boolean }) {
  const { spot, editing, on, press, label } = useNote(n);
  return (
    <View ref={spot} collapsable={false} style={{ borderBottomWidth: last ? 0 : 1, borderColor: colors.line }}>
      <Press onPress={press} label={label} scale={0.985} outer={{ marginHorizontal: -10 }} style={{ height: 44, paddingHorizontal: 10, borderRadius: 10, flexDirection: 'row', alignItems: 'center', gap: 12 }}>
        {editing && <TickBox on={on} />}
        <Text numberOfLines={1} style={{ flex: 1, fontFamily: fonts.sansMed, fontSize: 16, lineHeight: 22, color: colors.text }}>{n.title}</Text>
        <Text style={{ fontFamily: fonts.sans, fontSize: 13, color: colors.inkSoft }}>{shortWhen(n.updatedAt)}</Text>
      </Press>
    </View>
  );
}

const W = 128, H = 152, GAP = 12, EDGE = 20;

/** Recent notes as small pages in a row to swipe through, newest first. The row runs to both edges of the screen, and
 *  comes to rest with a page on the left margin. */
export function NotePages({ notes }: { notes: Note[] }) {
  const row = useRef<React.ComponentRef<typeof ScrollView>>(null);
  // A new note goes first, so the row goes back to its start to show it.
  const first = notes[0]?.id;
  useEffect(() => { row.current?.scrollTo({ x: 0, animated: true }); }, [first]);
  const pages = (
    <ScrollView ref={row} horizontal showsHorizontalScrollIndicator={false} snapToInterval={W + GAP} decelerationRate={0.99} contentContainerStyle={{ gap: GAP, paddingLeft: EDGE, paddingRight: 80, paddingTop: 2, paddingBottom: 14 }}>
      {notes.map((n) => <NotePage key={n.id} note={n} />)}
    </ScrollView>
  );
  // On the right the pages themselves blur and go into the paper. The last one can be brought clear of it.
  if (softLive) return <Soft edgeRight={78}>{pages}</Soft>;
  return (
    <View>
      {pages}
      <LinearGradient pointerEvents="none" colors={['rgba(244,241,234,0)', 'rgba(244,241,234,0.5)', colors.paper]} start={{ x: 0, y: 0 }} end={{ x: 1, y: 0 }} style={{ position: 'absolute', right: 0, top: 0, bottom: 0, width: 60 }} />
    </View>
  );
}

/** One page: the title, then the first lines as they are in the note, fading out at the foot. The day is written under it.
 *  The writing does not grow with the phone's text size. */
function NotePage({ note: n }: { note: Note }) {
  const { spot, editing, on, press, label } = useNote(n);
  const ink = colors.page;
  const words = { fontFamily: n.kind === 'poem' ? fonts.serifItalic : fonts.serif, fontSize: 10.5, lineHeight: 14, color: ink, includeFontPadding: false } as const;
  return (
    <Press onPress={press} label={label} scale={0.95} style={{ width: W, gap: 7 }}>
      <View ref={spot} collapsable={false} style={{ width: W, height: H, borderRadius: 6, backgroundColor: colors.card, borderWidth: on ? 1.5 : 1, borderColor: on ? colors.ink : colors.rule, overflow: 'hidden', paddingHorizontal: 11, paddingTop: 12 }}>
        <Text allowFontScaling={false} numberOfLines={2} style={{ fontFamily: fonts.serifBold, fontSize: 15, lineHeight: 18, color: colors.text, marginBottom: 8, includeFontPadding: false }}>{n.title}</Text>
        {n.kind === 'poem' ? poemLines(n).slice(0, 9).map((l, i) => <Text key={i} allowFontScaling={false} style={words}>{l || ' '}</Text>)
          : n.kind === 'text' ? <Text allowFontScaling={false} style={words}>{paragraphs(n).join('\n\n') || 'Empty'}</Text>
          : n.list.items.length === 0 ? <Text allowFontScaling={false} style={words}>Empty</Text>
          : n.list.items.slice(0, 7).map((it) => (
            <View key={it.id} style={{ flexDirection: 'row', alignItems: 'center', gap: 5, height: 14, marginBottom: 4 }}>
              <View style={{ width: 7, height: 7, borderRadius: 4, borderWidth: 1, borderColor: colors.ink, backgroundColor: it.checked ? colors.ink : 'transparent' }} />
              <Text allowFontScaling={false} numberOfLines={1} style={[words, { flex: 1 }, it.checked && { color: colors.inkSoft, textDecorationLine: 'line-through' }]}>{it.name}</Text>
            </View>
          ))}
      </View>
      {/* The foot of the page fades into the paper. */}
      {<LinearGradient pointerEvents="none" colors={['rgba(244,241,234,0)', 'rgba(244,241,234,0.55)']} style={[StyleSheet.absoluteFill, { top: H * 0.84, bottom: undefined, height: H * 0.16 }]} />}
      {editing && <View style={{ position: 'absolute', right: 8, top: H - 28 }}><TickBox on={on} size={20} /></View>}
      <View style={{ flexDirection: 'row', alignItems: 'center', gap: 5, paddingLeft: 2 }}>
        <Text style={{ fontFamily: fonts.sans, fontSize: 12, lineHeight: 16, color: colors.inkSoft }}>{shortWhen(n.updatedAt)}</Text>
      </View>
    </Press>
  );
}
