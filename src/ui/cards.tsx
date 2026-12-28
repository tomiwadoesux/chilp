import React from 'react';
import { Alert, Pressable, Text, View } from 'react-native';
import Svg, { Circle } from 'react-native-svg';
import * as Haptics from 'expo-haptics';
import { colors, fonts } from './theme';
import { useStore, doneCount, shortWhen, isWritten, paragraphs, poemLines, preview, type Note, type View2 } from '../store';
import { BOTTOM, frost, Icon, Press, TranscriptStrip } from './parts';

/** The small dithered square that stands for a note's folder. */
export function Cover({ on }: { on?: boolean }) {
  if (on) return <View style={{ width: 14, height: 14, borderRadius: 4, backgroundColor: colors.paper, alignItems: 'center', justifyContent: 'center' }}><Icon name="check" size={10} width={3} /></View>;
  return (
    <View style={{ width: 14, height: 14, borderRadius: 4, borderWidth: 1.2, borderColor: colors.ink, backgroundColor: colors.paper, overflow: 'hidden' }}>
      <Svg width={12} height={12}>
        {[1.5, 4.5, 7.5, 10.5].flatMap((y) => [1.5, 4.5, 7.5, 10.5].map((x) => <Circle key={`${x}:${y}`} cx={x} cy={y} r={0.55} fill={colors.ink} />))}
      </Svg>
    </View>
  );
}

function Track({ pct, width }: { pct: number; width?: number }) {
  return (
    <View style={[{ height: 5, borderRadius: 3, overflow: 'hidden', backgroundColor: 'rgba(25,56,130,0.16)' }, width ? { width } : { flex: 1 }]}>
      <View style={{ height: 5, borderRadius: 3, width: `${Math.round(pct * 100)}%`, backgroundColor: colors.ink }} />
    </View>
  );
}

function Tick({ done, size, soft }: { done: boolean; size: number; soft?: boolean }) {
  return (
    <View style={{ width: size, height: size, borderRadius: size / 2, borderWidth: 1.1, borderColor: soft ? colors.paper : colors.ink, backgroundColor: done ? (soft ? colors.paper : colors.ink) : 'transparent', alignItems: 'center', justifyContent: 'center' }}>
      {done && <Icon name="check" size={size - 3} width={3.4} color={soft ? colors.ink : colors.paper} />}
    </View>
  );
}

/** Tap opens the note. In edit mode a tap selects it instead, and the card inverts. */
function useNotePress(n: Note) {
  const editing = useStore((s) => s.editing);
  const on = useStore((s) => s.selected.includes(n.id));
  const press = () => {
    const st = useStore.getState();
    if (st.editing) { void Haptics.selectionAsync(); st.toggleSelected(n.id); } else st.push({ name: 'note', id: n.id });
  };
  return { editing, on: editing && on, press };
}

/** Box view: two to a row, with purposely tiny text so the box shows almost the whole note. */
export function NoteCard({ note: n }: { note: Note }) {
  const { on, press } = useNotePress(n);
  const total = n.list.items.length;
  const fg = on ? colors.paper : colors.text;
  const soft = on ? 'rgba(244,241,234,0.75)' : colors.inkSoft;
  return (
    <Press onPress={press} scale={0.97} label={n.title} outer={{ width: '48.3%' }} style={{ height: 248, paddingHorizontal: 16, paddingTop: 16, paddingBottom: 14, borderRadius: 20, backgroundColor: on ? colors.ink : colors.card, borderWidth: 1, borderColor: on ? colors.ink : colors.cardRule }}>
      <View style={{ flexDirection: 'row', alignItems: 'center', gap: 7, height: 16, marginBottom: 12 }}>
        <Cover on={on} />
        <Text numberOfLines={1} style={{ flex: 1, fontFamily: fonts.sansMed, fontSize: 12, color: soft }}>{n.folder}</Text>
        <Text style={{ fontFamily: fonts.sans, fontSize: 12, color: soft }}>{shortWhen(n.updatedAt)}</Text>
      </View>
      <Text numberOfLines={2} style={{ fontFamily: fonts.serifBold, fontSize: 18, lineHeight: 23, color: fg, marginBottom: 8 }}>{n.title}</Text>
      <View style={{ flex: 1, overflow: 'hidden' }}>
        {n.kind === 'text' && <Text numberOfLines={11} style={{ fontFamily: fonts.serif, fontSize: 10, lineHeight: 15, color: on ? colors.paper : colors.note }}>{paragraphs(n).join('\n') || 'Empty'}</Text>}
        {n.kind === 'poem' && (
          // A poem keeps its lines, in italic, with a thin rule down the left.
          <View style={{ borderLeftWidth: 1, borderColor: on ? 'rgba(244,241,234,0.5)' : colors.rule, paddingLeft: 9 }}>
            {poemLines(n).filter(Boolean).slice(0, 10).map((l, i) => <Text key={i} numberOfLines={1} style={{ fontFamily: fonts.serifItalic, fontSize: 10, lineHeight: 15, color: on ? colors.paper : colors.note }}>{l}</Text>)}
          </View>
        )}
        {!isWritten(n) && n.list.items.slice(0, 10).map((it) => (
          <View key={it.id} style={{ flexDirection: 'row', alignItems: 'center', gap: 6, height: 15 }}>
            <Tick done={it.checked} size={9} soft={on} />
            <Text numberOfLines={1} style={{ flex: 1, fontFamily: fonts.serif, fontSize: 10, lineHeight: 15, color: it.checked ? soft : on ? colors.paper : colors.note, textDecorationLine: it.checked ? 'line-through' : 'none' }}>{it.name}</Text>
          </View>
        ))}
        {total === 0 && !isWritten(n) && <Text style={{ fontFamily: fonts.serif, fontSize: 10, lineHeight: 15, color: soft }}>Empty</Text>}
      </View>
      {total > 0 && !isWritten(n) && (
        <View style={{ flexDirection: 'row', alignItems: 'center', gap: 10, height: 14, marginTop: 12 }}>
          <Track pct={doneCount(n) / total} />
          <Text style={{ fontFamily: fonts.sans, fontSize: 11, color: soft }}>{doneCount(n)} of {total}</Text>
        </View>
      )}
    </Press>
  );
}

/** List view: one slim card a note, title and where it lives on the first line, its first items on the second. */
export function NoteRowCard({ note: n }: { note: Note }) {
  const { on, press } = useNotePress(n);
  const total = n.list.items.length;
  const fg = on ? colors.paper : colors.text;
  const soft = on ? 'rgba(244,241,234,0.75)' : colors.inkSoft;
  return (
    <Press onPress={press} scale={0.98} label={n.title} style={{ paddingHorizontal: 14, paddingVertical: 11, borderRadius: 16, backgroundColor: on ? colors.ink : colors.card, borderWidth: 1, borderColor: on ? colors.ink : colors.cardRule, gap: 3 }}>
      <View style={{ flexDirection: 'row', alignItems: 'center', gap: 8, height: 22 }}>
        <Cover on={on} />
        <Text numberOfLines={1} style={{ flex: 1, fontFamily: fonts.serifBold, fontSize: 16, lineHeight: 22, color: fg }}>{n.title}</Text>
        <Text style={{ fontFamily: fonts.sans, fontSize: 12, color: soft }}>{n.folder} · {shortWhen(n.updatedAt)}</Text>
      </View>
      <View style={{ flexDirection: 'row', alignItems: 'center', gap: 10, height: 20, paddingLeft: 22 }}>
        <View style={{ flex: 1, flexDirection: 'row', alignItems: 'center', gap: 12, overflow: 'hidden' }}>
          {isWritten(n) && <Text numberOfLines={1} style={{ flex: 1, fontFamily: n.kind === 'poem' ? fonts.serifItalic : fonts.serif, fontSize: 14, lineHeight: 20, color: fg }}>{preview(n)}</Text>}
          {!isWritten(n) && n.list.items.slice(0, 4).map((it) => (
            <View key={it.id} style={{ flexDirection: 'row', alignItems: 'center', gap: 6 }}>
              <Tick done={it.checked} size={11} soft={on} />
              <Text numberOfLines={1} style={{ fontFamily: fonts.serif, fontSize: 14, lineHeight: 20, color: it.checked ? soft : fg, textDecorationLine: it.checked ? 'line-through' : 'none' }}>{it.name}</Text>
            </View>
          ))}
          {total === 0 && !isWritten(n) && <Text style={{ fontFamily: fonts.serif, fontSize: 14, color: soft }}>Empty</Text>}
        </View>
        {total > 0 && !isWritten(n) && <Track pct={doneCount(n) / total} width={28} />}
        {total > 0 && !isWritten(n) && <Text style={{ fontFamily: fonts.sans, fontSize: 11, color: soft }}>{doneCount(n)} of {total}</Text>}
      </View>
    </Press>
  );
}

export function NoteGrid({ notes, view }: { notes: Note[]; view: View2 }) {
  if (view === 'list') return <View style={{ gap: 8 }}>{notes.map((n) => <NoteRowCard key={n.id} note={n} />)}</View>;
  return <View style={{ flexDirection: 'row', flexWrap: 'wrap', justifyContent: 'space-between', rowGap: 12 }}>{notes.map((n) => <NoteCard key={n.id} note={n} />)}</View>;
}

/** The upright switch between list view and box view. */
export function ViewSwitch({ view, onChange }: { view: View2; onChange: (v: View2) => void }) {
  return (
    <View accessibilityLabel="View" style={[frost, { width: 38, borderRadius: 19, paddingVertical: 4, alignItems: 'center', gap: 2 }]}>
      {(['list', 'grid'] as const).map((v) => (
        <Pressable key={v} onPress={() => { void Haptics.selectionAsync(); onChange(v); }} accessibilityRole="button" accessibilityLabel={v === 'list' ? 'List view' : 'Box view'} accessibilityState={{ selected: view === v }} hitSlop={{ left: 10, right: 10, top: 3, bottom: 3 }} style={{ width: 28, height: 30, borderRadius: 14, alignItems: 'center', justifyContent: 'center', backgroundColor: view === v ? colors.ink : 'transparent' }}>
          <Icon name={v} size={15} width={2.2} color={view === v ? colors.paper : colors.ink} />
        </Pressable>
      ))}
    </View>
  );
}

/** “Dinner for six” and “Sunday”, or the first two and how many more. */
const named = (names: string[]) => {
  const q = names.map((n) => `“${n}”`);
  return q.length <= 2 ? q.join(' and ') : `${q.slice(0, 2).join(', ')} and ${q.length - 2} more`;
};

/** Search field and room for the New note button, the same on every list screen. In edit mode it becomes the bar for what is selected:
 *  Delete for notes, Rename and Delete for folders. Deleting asks once, with the phone's own alert. */
export function BottomBar({ folders, onRename }: { folders?: boolean; onRename?: (name: string) => void }) {
  const editing = useStore((s) => s.editing);
  const selected = useStore((s) => s.selected);
  const count = selected.length;
  const push = useStore((s) => s.push);
  if (editing) {
    const what = folders ? 'folder' : 'note';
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
    const action = (icon: 'pencil' | 'trash', label: string, color: string, on: boolean, onPress: () => void) => (
      <Pressable onPress={onPress} disabled={!on} accessibilityRole="button" accessibilityLabel={label} style={{ flex: 1, height: 56, alignItems: 'center', justifyContent: 'center', gap: 3, opacity: on ? 1 : 0.4 }}>
        <Icon name={icon} size={18} width={1.9} color={color} />
        <Text style={{ fontFamily: fonts.sansBold, fontSize: 12, color }}>{label}</Text>
      </Pressable>
    );
    return (
      <View style={{ position: 'absolute', left: 0, right: 0, bottom: BOTTOM, gap: 8, paddingHorizontal: 16 }}>
        <Text style={{ alignSelf: 'center', fontFamily: fonts.sans, fontSize: 13, color: colors.inkSoft, backgroundColor: colors.paper, paddingHorizontal: 12, paddingVertical: 4, borderRadius: 12, overflow: 'hidden' }}>{count === 0 ? `Tap ${what}s to select them` : `${count} ${what}${count === 1 ? '' : 's'} selected`}</Text>
        <View style={[frost, { borderRadius: 22, flexDirection: 'row', alignItems: 'center', paddingHorizontal: 6 }]}>
          {folders && action('pencil', 'Rename', colors.ink, count === 1, () => onRename?.(selected[0]))}
          {action('trash', 'Delete', colors.live, count > 0, askDelete)}
        </View>
      </View>
    );
  }
  return (
    <View style={{ position: 'absolute', left: 0, right: 0, bottom: BOTTOM, gap: 10 }}>
      <TranscriptStrip />
      <View style={{ flexDirection: 'row', alignItems: 'center', gap: 10, paddingHorizontal: 16 }}>
        <Press onPress={() => { useStore.getState().set({ searchQuery: '' }); push({ name: 'search' }); }} scale={0.98} label="Search anything" outer={{ flex: 1 }} style={[frost, { height: 46, borderRadius: 23, flexDirection: 'row', alignItems: 'center', gap: 10, paddingHorizontal: 16 }]}>
          <Icon name="search" size={18} color={colors.inkSoft} />
          <Text style={{ fontFamily: fonts.sans, fontSize: 16, color: colors.inkSoft }}>Search anything</Text>
        </Press>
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
    <Press onPress={() => { void Haptics.selectionAsync(); useStore.getState().set({ editing: !editing, selected: [] }); }} label={editing ? 'Done' : 'Edit'} style={[frost, { height: 38, borderRadius: 19, paddingHorizontal: 14, alignItems: 'center', justifyContent: 'center' }, editing && { backgroundColor: colors.ink, borderColor: colors.ink }]}>
      <Text style={{ fontFamily: fonts.sansBold, fontSize: 15, color: editing ? colors.paper : colors.ink }}>{editing ? 'Done' : 'Edit'}</Text>
    </Press>
  );
}

/** Select all, shown on the left while editing folders. */
export function SelectAllChip({ ids }: { ids: string[] }) {
  const all = useStore((s) => ids.length > 0 && ids.every((i) => s.selected.includes(i)));
  return (
    <Press onPress={() => { void Haptics.selectionAsync(); useStore.getState().set({ selected: all ? [] : ids }); }} label={all ? 'Select none' : 'Select all'} style={[frost, { height: 38, borderRadius: 19, paddingHorizontal: 14, alignItems: 'center', justifyContent: 'center' }]}>
      <Text style={{ fontFamily: fonts.sansBold, fontSize: 15, color: colors.ink }}>{all ? 'Select none' : 'Select all'}</Text>
    </Press>
  );
}
