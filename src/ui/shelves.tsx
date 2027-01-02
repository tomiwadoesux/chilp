import React, { useEffect, useMemo, useState } from 'react';
import { Alert, Dimensions, Image, Keyboard, Pressable, ScrollView, Text, TextInput, View } from 'react-native';
import * as Haptics from 'expo-haptics';
import { colors, fonts } from './theme';
import { linesOf, shortWhen, useStore, type Note, type Shelf } from '../store';
import { BackChip, BOTTOM, BottomFade, ChipIcon, Press, SoftTop, TickBox, TOP, TopBar } from './parts';
import { BottomBar } from './cards';
import { ComposeHost } from './compose';
import { PageTitle, Sheet, SmallFolders } from './screens';

/** "today" and "yesterday" are small inside a line. Days and months keep their capital. */
const lowDay = (w: string) => (w === 'Today' || w === 'Yesterday' ? w.toLowerCase() : w);
const stacks = (n: number) => `${n} stack${n === 1 ? '' : 's'}`;

const TABS = require('../../assets/shelf/shelf-tabs.png'), TABS_SMALL = require('../../assets/shelf/shelf-tabs-small.png');
/** Where each tab's name goes: the newest stack's is in front. */
const TAB = [[25, 48, 42], [55, 30, 38], [84, 13, 38]];

/** What a shelf shows: the names of its stacks, the newest first, and the newest note of all. `newest` is every note, newest first. */
function frontOf(shelf: Shelf, newest: Note[]) {
  const order: string[] = [];
  let note: Note | undefined;
  for (const n of newest) if (shelf.stacks.includes(n.folder) && !order.includes(n.folder)) { order.push(n.folder); note ??= n; }
  return { stacks: [...order, ...shelf.stacks.filter((s) => !order.includes(s))], note };
}

/**
 * A shelf: a folder with three index tabs, drawn in the same dots as the stacks and on the same grid (board 31). The tabs carry the
 * names of its three newest stacks and the front card shows the newest note.
 */
function SmallShelf({ stacks: names, title, lines }: { stacks: string[]; title: string; lines: string[] }) {
  return (
    <View importantForAccessibility="no-hide-descendants" style={{ width: 148, height: 142 }}>
      <Image source={TABS} fadeDuration={0} resizeMode="stretch" style={{ position: 'absolute', left: 0, top: 0, width: 148, height: 148 }} />
      {names.slice(0, 3).map((n, i) => <Text key={n} allowFontScaling={false} numberOfLines={1} style={{ position: 'absolute', left: TAB[i][0], top: TAB[i][1], width: TAB[i][2], fontFamily: fonts.sansBold, fontSize: 7.5, lineHeight: 11, letterSpacing: -0.1, color: colors.ink, includeFontPadding: false }}>{n}</Text>)}
      <Text allowFontScaling={false} numberOfLines={1} style={{ position: 'absolute', left: 27, top: 64, width: 94, fontFamily: fonts.serifBold, fontSize: 11.5, lineHeight: 13, color: colors.ink, includeFontPadding: false }}>{title}</Text>
      {lines.slice(0, 3).map((l, i) => <Text key={i} allowFontScaling={false} numberOfLines={1} style={{ position: 'absolute', left: 27, top: 80 + i * 10.5, width: 94, fontFamily: fonts.sans, fontSize: 8, lineHeight: 10.5, color: colors.inkSoft, includeFontPadding: false }}>{l}</Text>)}
    </View>
  );
}

/** Shelves three to a row, standing exactly where stacks would, with the name and how many stacks each one holds. */
export function ShelfGrid({ shelves }: { shelves: Shelf[] }) {
  const notes = useStore((s) => s.notes);
  const newest = useMemo(() => [...notes].sort((a, b) => b.updatedAt - a.updatedAt), [notes]);
  const W = Dimensions.get('window').width - 32, x = [-22, (W - 148) / 2, W - 126], row = 180 + 18;
  return (
    <View style={{ height: Math.ceil(shelves.length / 3) * row }}>
      {shelves.map((s, i) => {
        const f = frontOf(s, newest);
        return (
          <View key={s.name} pointerEvents="box-none" style={{ position: 'absolute', left: x[i % 3], top: Math.floor(i / 3) * row, width: 148 }}>
            <Press scale={0.95} label={`${s.name}, ${stacks(s.stacks.length)}`} onPress={() => { void Haptics.selectionAsync(); useStore.getState().push({ name: 'shelf', shelf: s.name }); }} style={{ width: 148, alignItems: 'center' }}>
              <SmallShelf stacks={f.stacks} title={f.note?.title ?? ''} lines={f.note ? linesOf(f.note) : []} />
              <Text numberOfLines={1} style={{ fontFamily: fonts.sansBold, fontSize: 15, lineHeight: 18, color: colors.text, marginTop: 3, maxWidth: 116 }}>{s.name}</Text>
              <Text style={{ fontFamily: fonts.sans, fontSize: 13, lineHeight: 16, color: colors.inkSoft, marginTop: 1 }}>{stacks(s.stacks.length)}</Text>
            </Press>
          </View>
        );
      })}
    </View>
  );
}

export function ShelvesScreen() {
  const shelves = useStore((s) => s.shelves);
  const pop = useStore((s) => s.pop);
  return (
    <View style={{ flex: 1 }}>
      <ComposeHost>
        <SoftTop>
          <ScrollView showsVerticalScrollIndicator={false} contentContainerStyle={{ paddingTop: TOP + 58, paddingHorizontal: 16, paddingBottom: 170 + BOTTOM }}>
            <PageTitle title="Shelves" sub={shelves.length ? `${shelves.length} shel${shelves.length === 1 ? 'f' : 'ves'}` : 'A shelf keeps stacks together. Say “new shelf, church”.'} />
            <ShelfGrid shelves={shelves} />
          </ScrollView>
        </SoftTop>
        <BottomFade />
        <BottomBar />
        <TopBar left={<BackChip onPress={pop} />} right={<ChipIcon name="plus" label="New shelf" onPress={() => useStore.getState().set({ newShelfOpen: true })} />} />
      </ComposeHost>
      <NewShelfSheet />
    </View>
  );
}

/** One shelf: the stacks that stand on it, the same as everywhere else. */
export function ShelfScreen({ name }: { name: string }) {
  const shelf = useStore((s) => s.shelves.find((x) => x.name === name));
  const notes = useStore((s) => s.notes);
  const folderNames = useStore((s) => s.folders);
  const pop = useStore((s) => s.pop);
  const st = useStore.getState();
  const newest = useMemo(() => [...notes].sort((a, b) => b.updatedAt - a.updatedAt), [notes]);
  const on = useMemo(() => st.folderList().filter((f) => shelf?.stacks.includes(f.name)), [notes, folderNames, shelf]);
  if (!shelf) return null;
  const total = on.reduce((n, f) => n + f.count, 0), latest = Math.max(0, ...on.map((f) => f.latest));
  const remove = () => Alert.alert(`Take down ${name}?`, 'The shelf goes. Its stacks and notes stay.', [{ text: 'Cancel', style: 'cancel' }, { text: 'Take down', style: 'destructive', onPress: () => { pop(); setTimeout(() => st.deleteShelf(name), 320); } }]);
  return (
    <View style={{ flex: 1 }}>
      <ComposeHost>
        <SoftTop>
          <ScrollView showsVerticalScrollIndicator={false} contentContainerStyle={{ paddingTop: TOP + 58, paddingHorizontal: 16, paddingBottom: 170 + BOTTOM }}>
            {/* The folder beside the name, the same way a stack's page begins (board 31c). */}
            <View style={{ flexDirection: 'row', alignItems: 'center', gap: 10, paddingHorizontal: 4, paddingBottom: 16 }}>
              <Image source={TABS_SMALL} fadeDuration={0} resizeMode="stretch" style={{ width: 52, height: 52 }} />
              <View style={{ width: 1, height: 30, backgroundColor: colors.rule }} />
              <View style={{ flex: 1 }}>
                <Text accessibilityRole="header" numberOfLines={1} style={{ fontFamily: fonts.serifBold, fontSize: 30, lineHeight: 34, letterSpacing: -0.3, color: colors.text }}>{name}</Text>
                <Text numberOfLines={1} adjustsFontSizeToFit minimumFontScale={0.8} style={{ fontFamily: fonts.sans, fontSize: 13, lineHeight: 18, color: colors.inkSoft, marginTop: 2 }}>{on.length ? `${stacks(on.length)} · ${total} note${total === 1 ? '' : 's'}${latest ? ` · last changed ${lowDay(shortWhen(latest))}` : ''}` : 'Nothing on it yet'}</Text>
              </View>
            </View>
            {on.length ? <SmallFolders folders={on} newest={newest} /> : (
              <Press onPress={() => st.set({ shelving: { shelf: name } })} label="Choose stacks" style={{ alignSelf: 'flex-start', height: 44, borderRadius: 22, paddingHorizontal: 18, marginLeft: 4, justifyContent: 'center', backgroundColor: colors.ink }}><Text style={{ fontFamily: fonts.sansBold, fontSize: 15, color: colors.paper }}>Choose stacks</Text></Press>
            )}
          </ScrollView>
        </SoftTop>
        <BottomFade />
        <BottomBar />
        <TopBar left={<BackChip onPress={pop} />} right={<><ChipIcon name="trash" label="Take down the shelf" onPress={remove} /><ChipIcon name="stackPlus" label="Choose stacks" onPress={() => st.set({ shelving: { shelf: name } })} /></>} />
      </ComposeHost>
      <ShelvingSheet />
    </View>
  );
}

/** Which stacks stand on a shelf, or which shelf some stacks go to. */
export function ShelvingSheet() {
  const what = useStore((s) => s.shelving);
  const shelves = useStore((s) => s.shelves);
  const st = useStore.getState();
  const [last, setLast] = useState(what);
  if (what && what !== last) setLast(what);
  const w = what ?? last;
  const close = () => st.set({ shelving: null });
  const row = (key: string, label: string, side: string, tick: boolean | null, onPress: () => void) => (
    <Pressable key={key} accessibilityRole={tick === null ? 'button' : 'checkbox'} accessibilityState={tick === null ? undefined : { checked: tick }} accessibilityLabel={label} onPress={() => { void Haptics.selectionAsync(); onPress(); }} style={({ pressed }) => ({ height: 52, flexDirection: 'row', alignItems: 'center', gap: 14, opacity: pressed ? 0.5 : 1 })}>
      {tick !== null && <TickBox on={tick} />}
      <Text numberOfLines={1} style={{ flex: 1, fontFamily: fonts.sansMed, fontSize: 17, color: colors.text }}>{label}</Text>
      <Text style={{ fontFamily: fonts.sans, fontSize: 13, color: colors.inkSoft }}>{side}</Text>
    </Pressable>
  );
  return (
    <Sheet visible={!!what} onClose={close}>
      {w && 'shelf' in w && (
        <>
          <Text style={{ fontFamily: fonts.serifBold, fontSize: 26, lineHeight: 32, color: colors.text, marginBottom: 6 }}>On {w.shelf}</Text>
          <ScrollView style={{ maxHeight: 400 }} showsVerticalScrollIndicator={false}>
            {st.folderList().map((f) => {
              const home = shelves.find((s) => s.stacks.includes(f.name));
              const on = home?.name === w.shelf;
              return row(f.name, f.name, home && !on ? `On ${home.name}` : `${f.count}`, on, () => (on ? st.unshelve(f.name) : st.shelve([f.name], w.shelf)));
            })}
          </ScrollView>
        </>
      )}
      {w && 'stacks' in w && (
        <>
          <Text style={{ fontFamily: fonts.serifBold, fontSize: 26, lineHeight: 32, color: colors.text, marginBottom: 6 }}>Put on a shelf</Text>
          <ScrollView style={{ maxHeight: 400 }} showsVerticalScrollIndicator={false}>
            {shelves.map((s) => row(s.name, s.name, stacks(s.stacks.length), null, () => { close(); st.shelve(w.stacks, s.name); }))}
            {row('new', 'New shelf', '', null, () => { st.set({ newShelfOpen: true }); setLast(w); })}
          </ScrollView>
        </>
      )}
    </Sheet>
  );
}

export function NewShelfSheet() {
  const open = useStore((s) => s.newShelfOpen);
  const [name, setName] = useState('');
  useEffect(() => { if (open) setName(''); }, [open]);
  const st = useStore.getState();
  const close = () => st.set({ newShelfOpen: false });
  const create = () => {
    if (!name.trim()) return;
    void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
    const w = useStore.getState().shelving, made = st.addShelf(name);
    Keyboard.dismiss();
    if (w && 'stacks' in w) { st.shelve(w.stacks, made); st.set({ newShelfOpen: false, shelving: null }); } else { close(); setTimeout(() => st.push({ name: 'shelf', shelf: made }), 180); }
  };
  return (
    <Sheet visible={open} onClose={close}>
      <Text style={{ fontFamily: fonts.serifBold, fontSize: 26, lineHeight: 32, color: colors.text }}>New shelf</Text>
      <Text style={{ fontFamily: fonts.sans, fontSize: 13, lineHeight: 18, color: colors.inkSoft, marginTop: 6 }}>Stacks that belong together stand on it.</Text>
      <View style={{ alignItems: 'center', marginTop: 4, marginBottom: 2 }}><SmallShelf stacks={name.trim() ? [name.trim()] : []} title="" lines={[]} /></View>
      <TextInput value={name} onChangeText={setName} placeholder="Church" placeholderTextColor="#9A958B" autoFocus returnKeyType="done" onSubmitEditing={create} accessibilityLabel="Name of the shelf" style={{ height: 50, borderRadius: 16, paddingHorizontal: 16, fontFamily: fonts.sans, fontSize: 17, color: colors.text, backgroundColor: colors.card, borderWidth: 1.5, borderColor: colors.ink }} />
      <View style={{ flexDirection: 'row', gap: 10, marginTop: 18 }}>
        <View style={{ flex: 1 }}><Press onPress={close} scale={0.97} style={{ height: 52, borderRadius: 26, alignItems: 'center', justifyContent: 'center', borderWidth: 1, borderColor: 'rgba(25,56,130,0.22)' }}><Text style={{ fontFamily: fonts.sansBold, fontSize: 16, color: colors.ink }}>Cancel</Text></Press></View>
        <View style={{ flex: 1 }}><Press onPress={create} scale={0.97} disabled={!name.trim()} style={{ height: 52, borderRadius: 26, alignItems: 'center', justifyContent: 'center', backgroundColor: colors.ink }}><Text style={{ fontFamily: fonts.sansBold, fontSize: 16, color: colors.paper }}>Make it</Text></Press></View>
      </View>
    </Sheet>
  );
}
