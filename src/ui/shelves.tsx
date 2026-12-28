import React, { useEffect, useMemo, useState } from 'react';
import { Alert, Image, Keyboard, Pressable, ScrollView, Text, TextInput, View } from 'react-native';
import * as Haptics from 'expo-haptics';
import { colors, fonts } from './theme';
import { useStore, type Shelf } from '../store';
import { BackChip, BOTTOM, BottomFade, ChipIcon, Press, SoftTop, TickBox, TOP, TopBar } from './parts';
import { BottomBar } from './cards';
import { ComposeHost } from './compose';
import { PageTitle, Sheet, SmallFolders } from './screens';

/** The quiet drawing: pale lines, so the stacks stay the strongest thing on Home. Two of them, turn about. */
const ART = [require('../../assets/shelf/ledge-0.png'), require('../../assets/shelf/ledge-1.png')];
const stacks = (n: number) => `${n} stack${n === 1 ? '' : 's'}`;

/** Shelves two to a row, with the name and how many stacks stand on each. */
export function ShelfGrid({ shelves }: { shelves: Shelf[] }) {
  return (
    <View style={{ flexDirection: 'row', flexWrap: 'wrap', justifyContent: 'space-between', rowGap: 24 }}>
      {shelves.map((s, i) => (
        <Press key={s.name} scale={0.97} label={`${s.name}, ${stacks(s.stacks.length)}`} onPress={() => { void Haptics.selectionAsync(); useStore.getState().push({ name: 'shelf', shelf: s.name }); }} style={{ width: 168, alignItems: 'center' }}>
          <Image source={ART[(i + (i >> 1)) % 2]} fadeDuration={0} resizeMode="stretch" style={{ width: 168, height: 76 }} />
          <Text numberOfLines={1} style={{ fontFamily: fonts.sansBold, fontSize: 15, lineHeight: 18, color: colors.text, marginTop: 6, maxWidth: 150 }}>{s.name}</Text>
          <Text style={{ fontFamily: fonts.sans, fontSize: 13, lineHeight: 16, color: colors.inkSoft, marginTop: 1 }}>{stacks(s.stacks.length)}</Text>
        </Press>
      ))}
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
  const remove = () => Alert.alert(`Take down ${name}?`, 'The shelf goes. Its stacks and notes stay.', [{ text: 'Cancel', style: 'cancel' }, { text: 'Take down', style: 'destructive', onPress: () => { pop(); setTimeout(() => st.deleteShelf(name), 320); } }]);
  return (
    <View style={{ flex: 1 }}>
      <ComposeHost>
        <SoftTop>
          <ScrollView showsVerticalScrollIndicator={false} contentContainerStyle={{ paddingTop: TOP + 58, paddingHorizontal: 16, paddingBottom: 170 + BOTTOM }}>
            <PageTitle title={name} sub={on.length ? stacks(on.length) : 'Nothing on it yet'} />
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
      <Image source={ART[0]} fadeDuration={0} resizeMode="stretch" style={{ alignSelf: 'center', width: 168, height: 76, marginTop: 18, marginBottom: 14 }} />
      <TextInput value={name} onChangeText={setName} placeholder="Church" placeholderTextColor="#9A958B" autoFocus returnKeyType="done" onSubmitEditing={create} accessibilityLabel="Name of the shelf" style={{ height: 50, borderRadius: 16, paddingHorizontal: 16, fontFamily: fonts.sans, fontSize: 17, color: colors.text, backgroundColor: colors.card, borderWidth: 1.5, borderColor: colors.ink }} />
      <View style={{ flexDirection: 'row', gap: 10, marginTop: 18 }}>
        <View style={{ flex: 1 }}><Press onPress={close} scale={0.97} style={{ height: 52, borderRadius: 26, alignItems: 'center', justifyContent: 'center', borderWidth: 1, borderColor: 'rgba(25,56,130,0.22)' }}><Text style={{ fontFamily: fonts.sansBold, fontSize: 16, color: colors.ink }}>Cancel</Text></Press></View>
        <View style={{ flex: 1 }}><Press onPress={create} scale={0.97} disabled={!name.trim()} style={{ height: 52, borderRadius: 26, alignItems: 'center', justifyContent: 'center', backgroundColor: colors.ink }}><Text style={{ fontFamily: fonts.sansBold, fontSize: 16, color: colors.paper }}>Make it</Text></Press></View>
      </View>
    </Sheet>
  );
}
