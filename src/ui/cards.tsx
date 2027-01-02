import React from 'react';
import { Alert, Pressable, StyleSheet, Text, View } from 'react-native';
import { LinearGradient } from 'expo-linear-gradient';
import * as Haptics from 'expo-haptics';
import { colors, fonts } from './theme';
import { useStore, doneCount, shortWhen, isWritten, paragraphs, poemLines, preview, type Note, type View2 } from '../store';
import { useVoice } from '../engine/voice';
import { BOTTOM, ChipIcon, frost, Icon, Press, spotOf, TickBox, topGlass } from './parts';
import { ReplyPill } from './reply';

function Track({ pct, width }: { pct: number; width?: number }) {
  return (
    <View style={[{ height: 5, borderRadius: 3, overflow: 'hidden', backgroundColor: 'rgba(25,56,130,0.16)' }, width ? { width } : { flex: 1 }]}>
      <View style={{ height: 5, borderRadius: 3, width: `${Math.round(pct * 100)}%`, backgroundColor: colors.ink }} />
    </View>
  );
}

function Tick({ done, size }: { done: boolean; size: number }) {
  return (
    <View style={{ width: size, height: size, borderRadius: size / 2, borderWidth: 1.1, borderColor: colors.ink, backgroundColor: done ? colors.ink : 'transparent', alignItems: 'center', justifyContent: 'center' }}>
      {done && <Icon name="check" size={size - 3} width={3.4} color={colors.paper} />}
    </View>
  );
}

/** A white card. Selected, it stays white with black text and gets a thin blue edge. */
const card = (on: boolean) => ({ backgroundColor: colors.card, borderWidth: on ? 1.5 : 1, borderColor: on ? colors.ink : colors.cardRule } as const);

/** Tap opens the note. In edit mode a tap ticks its box instead. */
function useNotePress(n: Note) {
  const spot = React.useRef<React.ComponentRef<typeof View>>(null);
  const editing = useStore((s) => s.editing);
  const on = useStore((s) => s.selected.includes(n.id));
  const press = () => {
    const st = useStore.getState();
    if (st.editing) { void Haptics.selectionAsync(); st.toggleSelected(n.id); } else spotOf(spot.current, (from) => st.push({ name: 'note', id: n.id, from }));
  };
  return { spot, editing, on: editing && on, press };
}

/** Box view: two to a row. The day, the name, and purposely tiny text so the box shows almost the whole note. */
export function NoteCard({ note: n }: { note: Note }) {
  const { spot, editing, on, press } = useNotePress(n);
  const total = n.list.items.length;
  return (
    <Press onPress={press} scale={0.97} label={`${n.title}, ${shortWhen(n.updatedAt)}${on ? ', selected' : ''}`} outer={{ width: '48.3%' }} style={[card(on), { height: 248, paddingHorizontal: on ? 15.5 : 16, paddingTop: on ? 15.5 : 16, paddingBottom: 14, borderRadius: 20 }]}>
      <View ref={spot} collapsable={false} pointerEvents="none" style={StyleSheet.absoluteFill} />
      <View style={{ flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', height: 16, marginBottom: 8 }}>
        <Text style={{ fontFamily: fonts.sans, fontSize: 12, lineHeight: 16, color: colors.inkSoft }}>{shortWhen(n.updatedAt)}</Text>
        {editing && <TickBox on={on} size={20} />}
      </View>
      <Text numberOfLines={2} style={{ fontFamily: fonts.serifBold, fontSize: 18, lineHeight: 23, color: colors.text, marginBottom: 8 }}>{n.title}</Text>
      <View style={{ flex: 1, overflow: 'hidden' }}>
        {n.kind === 'text' && <Text numberOfLines={11} style={{ fontFamily: fonts.serif, fontSize: 10, lineHeight: 15, color: colors.note }}>{paragraphs(n).join('\n') || 'Empty'}</Text>}
        {n.kind === 'poem' && (
          // A poem keeps its lines, in italic, with a thin rule down the left.
          <View style={{ borderLeftWidth: 1, borderColor: colors.rule, paddingLeft: 9 }}>
            {poemLines(n).filter(Boolean).slice(0, 10).map((l, i) => <Text key={i} numberOfLines={1} style={{ fontFamily: fonts.serifItalic, fontSize: 10, lineHeight: 15, color: colors.note }}>{l}</Text>)}
          </View>
        )}
        {!isWritten(n) && n.list.items.slice(0, 10).map((it) => (
          <View key={it.id} style={{ flexDirection: 'row', alignItems: 'center', gap: 6, height: 15 }}>
            <Tick done={it.checked} size={9} />
            <Text numberOfLines={1} style={{ flex: 1, fontFamily: fonts.serif, fontSize: 10, lineHeight: 15, color: it.checked ? colors.inkSoft : colors.note, textDecorationLine: it.checked ? 'line-through' : 'none' }}>{it.name}</Text>
          </View>
        ))}
        {total === 0 && !isWritten(n) && <Text style={{ fontFamily: fonts.serif, fontSize: 10, lineHeight: 15, color: colors.inkSoft }}>Empty</Text>}
      </View>
      {total > 0 && !isWritten(n) && (
        <View style={{ flexDirection: 'row', alignItems: 'center', gap: 10, height: 14, marginTop: 12 }}>
          <Track pct={doneCount(n) / total} />
          <Text style={{ fontFamily: fonts.sans, fontSize: 11, color: colors.inkSoft }}>{doneCount(n)} of {total}</Text>
        </View>
      )}
    </Press>
  );
}

/** List view: one slim card a note, the name and the day on the first line, its first items on the second. */
export function NoteRowCard({ note: n }: { note: Note }) {
  const { spot, editing, on, press } = useNotePress(n);
  const total = n.list.items.length;
  return (
    <Press onPress={press} scale={0.98} label={`${n.title}, ${shortWhen(n.updatedAt)}${on ? ', selected' : ''}`} style={[card(on), { flexDirection: 'row', alignItems: 'center', gap: 12, paddingHorizontal: on ? 13.5 : 14, paddingVertical: on ? 10.5 : 11, borderRadius: 16 }]}>
      <View ref={spot} collapsable={false} pointerEvents="none" style={StyleSheet.absoluteFill} />
      {editing && <TickBox on={on} />}
      <View style={{ flex: 1, gap: 3 }}>
        <View style={{ flexDirection: 'row', alignItems: 'center', gap: 8, height: 22 }}>
          <Text numberOfLines={1} style={{ flex: 1, fontFamily: fonts.serifBold, fontSize: 16, lineHeight: 22, color: colors.text }}>{n.title}</Text>
          <Text style={{ fontFamily: fonts.sans, fontSize: 12, color: colors.inkSoft }}>{shortWhen(n.updatedAt)}</Text>
        </View>
        <View style={{ flexDirection: 'row', alignItems: 'center', gap: 10, height: 20 }}>
          <View style={{ flex: 1, height: 20, flexDirection: 'row', alignItems: 'center', gap: 12, overflow: 'hidden' }}>
            {isWritten(n) && <Text numberOfLines={1} style={{ flex: 1, fontFamily: n.kind === 'poem' ? fonts.serifItalic : fonts.serif, fontSize: 14, lineHeight: 20, color: colors.page }}>{preview(n)}</Text>}
            {!isWritten(n) && n.list.items.slice(0, 4).map((it) => (
              <View key={it.id} style={{ flexDirection: 'row', alignItems: 'center', gap: 6 }}>
                <Tick done={it.checked} size={11} />
                <Text numberOfLines={1} style={{ fontFamily: fonts.serif, fontSize: 14, lineHeight: 20, color: it.checked ? colors.inkSoft : colors.text, textDecorationLine: it.checked ? 'line-through' : 'none' }}>{it.name}</Text>
              </View>
            ))}
            {total === 0 && !isWritten(n) && <Text style={{ fontFamily: fonts.serif, fontSize: 14, color: colors.inkSoft }}>Empty</Text>}
            {/* The line runs out where it meets the count. */}
            {total > 0 && !isWritten(n) && <LinearGradient pointerEvents="none" colors={['rgba(255,254,251,0)', colors.card]} start={{ x: 0, y: 0 }} end={{ x: 1, y: 0 }} style={{ position: 'absolute', right: 0, top: 0, bottom: 0, width: 24 }} />}
          </View>
          {total > 0 && !isWritten(n) && <Track pct={doneCount(n) / total} width={28} />}
          {total > 0 && !isWritten(n) && <Text style={{ fontFamily: fonts.sans, fontSize: 11, color: colors.inkSoft }}>{doneCount(n)} of {total}</Text>}
        </View>
      </View>
    </Press>
  );
}

export function NoteGrid({ notes, view }: { notes: Note[]; view: View2 }) {
  if (view === 'list') return <View style={{ gap: 8 }}>{notes.map((n) => <NoteRowCard key={n.id} note={n} />)}</View>;
  return <View style={{ flexDirection: 'row', flexWrap: 'wrap', justifyContent: 'space-between', rowGap: 12 }}>{notes.map((n) => <NoteCard key={n.id} note={n} />)}</View>;
}

/** One button that shows the view you are in. A tap goes to the next one. */
export function ViewButton({ view, onChange }: { view: View2; onChange: (v: View2) => void }) {
  return <ChipIcon name={view} label={view === 'grid' ? 'Boxes. Tap for lines' : 'Lines. Tap for boxes'} onPress={() => { void Haptics.selectionAsync(); onChange(view === 'grid' ? 'list' : 'grid'); }} />;
}

/** “Dinner for six” and “Sunday”, or the first two and how many more. */
const named = (names: string[]) => {
  const q = names.map((n) => `“${n}”`);
  return q.length <= 2 ? q.join(' and ') : `${q.slice(0, 2).join(', ')} and ${q.length - 2} more`;
};

/** Search field and room for the New note button, the same on every list screen. In edit mode it becomes the bar for what is selected:
 *  Delete for notes, Rename and Delete for folders. Deleting asks once, with the phone's own alert. */
export function BottomBar({ folders, onRename, onMove }: { folders?: boolean; onRename?: (name: string) => void; onMove?: () => void }) {
  const { seek } = useVoice();
  const allPinned = useStore((s) => s.selected.length > 0 && !folders && s.notes.filter((n) => s.selected.includes(n.id)).every((n) => n.pinned));
  const editing = useStore((s) => s.editing);
  const selected = useStore((s) => s.selected);
  const count = selected.length;
  if (editing) {
    const what = folders ? 'stack' : 'note';
    const askDelete = () => {
      const st = useStore.getState();
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Warning);
      const names = folders ? selected : st.notes.filter((n) => selected.includes(n.id)).map((n) => n.title);
      const inside = folders ? st.notes.filter((n) => selected.includes(n.folder)).length : 0;
      Alert.alert(
        `Delete ${count} ${what}${count === 1 ? '' : 's'}?`,
        folders
          ? `${named(names)} and the ${inside} note${inside === 1 ? '' : 's'} inside will be removed from this phone. You can’t undo this.`
          : `${named(names)} will be removed from this phone. You can’t undo this.`,
        [{ text: 'Cancel', style: 'cancel' }, { text: 'Delete', style: 'destructive', onPress: () => (folders ? st.deleteFolders(selected) : st.deleteSelected()) }],
      );
    };
    const action = (icon: 'pencil' | 'trash' | 'pin' | 'stack' | 'shelf', label: string, color: string, on: boolean, onPress: () => void) => (
      <Pressable onPress={onPress} disabled={!on} accessibilityRole="button" accessibilityLabel={label} style={{ flex: 1, height: 56, alignItems: 'center', justifyContent: 'center', gap: 3, opacity: on ? 1 : 0.4 }}>
        <Icon name={icon} size={18} width={1.9} color={color} />
        <Text style={{ fontFamily: fonts.sansBold, fontSize: 12, color }}>{label}</Text>
      </Pressable>
    );
    return (
      <View style={{ position: 'absolute', left: 0, right: 0, bottom: BOTTOM, gap: 8, paddingHorizontal: 16 }}>
        <Text style={{ alignSelf: 'center', fontFamily: fonts.sans, fontSize: 13, color: colors.inkSoft, backgroundColor: colors.paper, paddingHorizontal: 12, paddingVertical: 4, borderRadius: 12, overflow: 'hidden' }}>{count === 0 ? `Tap ${what}s to select them` : `${count} ${what}${count === 1 ? '' : 's'} selected`}</Text>
        <View style={[frost, { borderRadius: 22, flexDirection: 'row', alignItems: 'center', paddingHorizontal: 6 }]}>
          {folders && action('shelf', 'Shelf', colors.ink, count > 0, () => useStore.getState().set({ shelving: { stacks: selected } }))}
          {folders && action('pencil', 'Rename', colors.ink, count === 1, () => onRename?.(selected[0]))}
          {!folders && action('pin', allPinned ? 'Unpin' : 'Pin', colors.ink, count > 0, () => { void Haptics.selectionAsync(); useStore.getState().pinSelected(!allPinned); })}
          {!folders && action('stack', 'Move', colors.ink, count > 0, () => onMove?.())}
          {action('trash', 'Delete', colors.live, count > 0, askDelete)}
        </View>
      </View>
    );
  }
  return (
    <View style={{ position: 'absolute', left: 0, right: 0, bottom: BOTTOM, gap: 10 }}>
      <ReplyPill />
      <View style={{ flexDirection: 'row', alignItems: 'center', gap: 10, paddingHorizontal: 16 }}>
        {/* A tap here starts listening, with the same circle as a new note. Typing is one tap further. */}
        <View style={{ flex: 1 }}>
        <Press onPress={() => { void Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light); seek(); }} scale={0.98} label="Search anything" style={[frost, { height: 44, borderRadius: 22, flexDirection: 'row', alignItems: 'center', gap: 10, paddingHorizontal: 16 }]}>
          <Icon name="search" size={18} color={colors.inkSoft} />
          <Text style={{ fontFamily: fonts.sans, fontSize: 16, color: colors.inkSoft }}>Search anything</Text>
        </Press>
        </View>
        {/* The New note button sits here; ComposeHost draws it above everything else. */}
        <View style={{ width: 56, height: 56 }} />
      </View>
    </View>
  );
}

/** Edit, or Done while editing. */
export function EditChip() {
  const editing = useStore((s) => s.editing);
  return (
    <Press onPress={() => { void Haptics.selectionAsync(); useStore.getState().set({ editing: !editing, selected: [] }); }} label={editing ? 'Done' : 'Edit'} style={[topGlass, { paddingHorizontal: 14 }, editing && { backgroundColor: colors.ink, borderColor: colors.ink }]}>
      <Text style={{ fontFamily: fonts.sansBold, fontSize: 15, color: editing ? colors.paper : colors.ink }}>{editing ? 'Done' : 'Edit'}</Text>
    </Press>
  );
}

/** Select all, shown on the left while editing. */
export function SelectAllChip({ ids }: { ids: string[] }) {
  const all = useStore((s) => ids.length > 0 && ids.every((i) => s.selected.includes(i)));
  return (
    <Press onPress={() => { void Haptics.selectionAsync(); useStore.getState().set({ selected: all ? [] : ids }); }} label={all ? 'Select none' : 'Select all'} style={[topGlass, { paddingHorizontal: 14 }]}>
      <Text style={{ fontFamily: fonts.sansBold, fontSize: 15, color: colors.ink }}>{all ? 'Select none' : 'Select all'}</Text>
    </Press>
  );
}
