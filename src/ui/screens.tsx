import React, { useEffect, useMemo, useRef, useState } from 'react';
import { Alert, Animated, LayoutAnimation, Modal, Platform, Pressable, ScrollView, Share, Text, TextInput, UIManager, View } from 'react-native';
import * as Haptics from 'expo-haptics';
import { colors, fonts } from './theme';
import { useStore, doneCount, preview, shortWhen, type Mode, type Note } from '../store';
import { BottomFade, ChipIcon, ChipText, FolderGlyph, FolderTile, frost, Icon, NoteRows, Press, Rise, SectionHeading, SeeAll, TalkButton, TOP, BOTTOM, useKeyboard, TopBar, TranscriptStrip } from './parts';
import { SECTION_ORDER, sectionFor } from '../core/sections';
import { tokens } from '../core/fuzzy';
import { startDeviceSetup, totalMb } from '../engine/setup';
import { readLog } from '../log';
import type { Item } from '../core/types';

if (Platform.OS === 'android' && UIManager.setLayoutAnimationEnabledExperimental) UIManager.setLayoutAnimationEnabledExperimental(true);
const ease = () => LayoutAnimation.configureNext(LayoutAnimation.create(280, 'easeInEaseOut', 'opacity'));

const H1 = { fontFamily: fonts.serifBold, fontSize: 32, lineHeight: 38, color: colors.ink } as const;
const SUB = { fontFamily: fonts.sans, fontSize: 13, color: colors.inkSoft } as const;
const gb = (mb: number) => (mb >= 1000 ? `${(mb / 1000).toFixed(1)} GB` : `${Math.round(mb)} MB`);

// ---------- Home

export function Home() {
  const notes = useStore((s) => s.notes);
  const push = useStore((s) => s.push);
  const folderList = useStore((s) => s.folderList);
  const folderNames = useStore((s) => s.folders);
  const [settings, setSettings] = useState(false);
  const [newFolder, setNewFolder] = useState(false);

  const newest = useMemo(() => [...notes].sort((a, b) => b.updatedAt - a.updatedAt), [notes]);
  const pinned = newest.filter((n) => n.pinned).slice(0, 3);
  const recent = newest.filter((n) => !n.pinned).slice(0, 6);
  const allFolders = useMemo(() => folderList(), [notes, folderNames]);
  const folders = allFolders.slice(0, 5);
  const cardsFor = (name: string) => newest.filter((n) => n.folder === name).slice(0, 3).map((n) => ({ title: n.title, snippet: preview(n) }));

  return (
    <View style={{ flex: 1, backgroundColor: colors.paper }}>
      <ScrollView showsVerticalScrollIndicator={false} contentContainerStyle={{ paddingTop: TOP + 50, paddingHorizontal: 16, paddingBottom: 170 + BOTTOM }}>
        {pinned.length > 0 && (
          <Rise order={0}>
            <SectionHeading icon="pin" text="Pinned" />
            <NoteRows notes={pinned} />
          </Rise>
        )}
        <Rise order={1} style={{ marginTop: 6 }}>
          <SectionHeading icon="clock" text="Recent" right={<SeeAll onPress={() => push({ name: 'recent' })} />} />
          {recent.length ? <NoteRows notes={recent} /> : (
            <View style={[frost, { borderRadius: 20, padding: 16 }]}>
              <Text style={{ fontFamily: fonts.sans, fontSize: 14, color: colors.inkSoft }}>Nothing yet. Hold the talk button and say it.</Text>
            </View>
          )}
        </Rise>
        <Rise order={2} style={{ marginTop: 10 }}>
          <SectionHeading icon="folder" text={`Folders (${allFolders.length})`} />
          <View style={{ flexDirection: 'row', justifyContent: folders.length >= 3 ? 'space-between' : 'flex-start', gap: folders.length >= 3 ? 0 : 26, paddingHorizontal: 12 }}>
            {folders.slice(0, 3).map((f) => <FolderTile key={f.name} name={f.name} count={f.count} cards={cardsFor(f.name)} size={96} onPress={() => push({ name: 'folder', folder: f.name })} />)}
          </View>
          {folders.length > 3 && (
            <View style={{ flexDirection: 'row', justifyContent: 'center', gap: 28, marginTop: 10 }}>
              {folders.slice(3, 5).map((f) => <FolderTile key={f.name} name={f.name} count={f.count} cards={cardsFor(f.name)} size={100} onPress={() => push({ name: 'folder', folder: f.name })} />)}
            </View>
          )}
        </Rise>
      </ScrollView>

      <BottomFade />
      <View style={{ position: 'absolute', left: 0, right: 0, bottom: BOTTOM, gap: 10 }}>
        <TranscriptStrip />
        <View style={{ flexDirection: 'row', alignItems: 'center', gap: 10, paddingHorizontal: 16 }}>
          <Press onPress={() => { useStore.getState().set({ searchQuery: '' }); push({ name: 'search' }); }} scale={0.98} label="Search anything" outer={{ flex: 1 }} style={[frost, { height: 46, borderRadius: 23, flexDirection: 'row', alignItems: 'center', gap: 10, paddingHorizontal: 16 }]}>
            <Icon name="search" size={18} color={colors.inkSoft} />
            <Text style={{ fontFamily: fonts.sans, fontSize: 16, color: colors.inkSoft }}>Search anything</Text>
          </Press>
          <TalkButton />
        </View>
      </View>

      <TopBar
        left={<ChipIcon name="gear" label="Settings" onPress={() => setSettings(true)} />}
        right={<ChipIcon name="folderPlus" label="New folder" onPress={() => setNewFolder(true)} />}
      />
      <SettingsSheet visible={settings} onClose={() => setSettings(false)} />
      <NewFolderSheet visible={newFolder} onClose={() => setNewFolder(false)} />
    </View>
  );
}

// ---------- Note

export function NoteScreen({ id }: { id: string }) {
  const note = useStore((s) => s.notes.find((n) => n.id === id));
  const pop = useStore((s) => s.pop);
  const [sorting, setSorting] = useState(false);
  const [menu, setMenu] = useState(false);
  const tick = useStore((s) => s.tick);
  useEffect(() => { ease(); }, [tick]);
  if (!note) return null;

  const items = note.list.items;
  const sorted = note.list.grouped;
  const groups: { title: string; items: Item[] }[] = sorted ? groupBy(items) : [{ title: '', items }];
  const when = `${shortWhen(note.updatedAt)}, ${new Date(note.updatedAt).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' })}`;

  function sort() {
    if (sorting) return;
    void Haptics.selectionAsync();
    if (sorted) { ease(); useStore.getState().setGrouped(id, false); return; }
    setSorting(true);
    setTimeout(() => { ease(); useStore.getState().setGrouped(id, true); setSorting(false); void Haptics.selectionAsync(); }, 650);
  }

  return (
    <View style={{ flex: 1, backgroundColor: colors.paper }}>
      <ScrollView showsVerticalScrollIndicator={false} contentContainerStyle={{ paddingTop: TOP + 54, paddingHorizontal: 22, paddingBottom: 240 + BOTTOM }}>
        <Text style={H1}>{note.title}</Text>
        <View style={{ flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', marginTop: 2, marginBottom: 12, minHeight: 30 }}>
          <Text style={SUB}>{items.length ? `${when} · ${items.length} item${items.length === 1 ? '' : 's'}, ${doneCount(note)} done` : `${when} · empty`}</Text>
          {items.length > 0 && (
            <Press onPress={sort} label={sorted ? 'Sorted' : 'Sort'} style={{ height: 30, borderRadius: 15, paddingHorizontal: 12, flexDirection: 'row', alignItems: 'center', gap: 5, backgroundColor: sorted ? colors.ink : 'rgba(255,255,255,0.6)', borderWidth: 1, borderColor: sorted ? colors.ink : 'rgba(25,56,130,0.18)' }}>
              <Icon name={sorted ? 'check' : 'sort'} size={12} width={2.4} color={sorted ? colors.paper : colors.ink} />
              <Text style={{ fontFamily: fonts.sansBold, fontSize: 13, color: sorted ? colors.paper : colors.ink }}>{sorting ? 'Sorting' : sorted ? 'Sorted' : 'Sort'}</Text>
            </Press>
          )}
        </View>

        {items.length === 0 && (
          <View style={{ marginTop: 40, gap: 4 }}>
            <Text style={{ fontFamily: fonts.serif, fontSize: 22, color: colors.ink }}>Hold the button and say it.</Text>
            <Text style={{ fontFamily: fonts.sans, fontSize: 15, color: colors.inkSoft }}>A list, a line, a whole poem.</Text>
          </View>
        )}

        {groups.map((g) => (
          <View key={g.title || 'all'}>
            {!!g.title && <Text style={[SUB, { marginTop: 14, marginBottom: 2 }]}>{g.title}</Text>}
            {g.items.map((it, i) => (
              <Pressable key={it.id} onPress={() => { void Haptics.selectionAsync(); ease(); useStore.getState().toggleItem(id, it.id); }} style={{ flexDirection: 'row', alignItems: 'center', gap: 12, minHeight: 48, borderBottomWidth: i < g.items.length - 1 ? 1 : 0, borderColor: colors.rule }}>
                <View style={{ width: 22, height: 22, borderRadius: 11, borderWidth: 1.5, borderColor: it.checked ? colors.inkSoft : colors.ink, backgroundColor: it.checked ? colors.inkSoft : 'transparent', alignItems: 'center', justifyContent: 'center' }}>
                  {it.checked && <Icon name="check" size={13} width={2.8} color={colors.paper} />}
                </View>
                <Text style={{ flex: 1, fontFamily: fonts.serif, fontSize: 19, color: it.checked ? colors.inkSoft : colors.ink, textDecorationLine: it.checked ? 'line-through' : 'none' }}>{it.name}</Text>
                {!!it.qty && <Text style={SUB}>{it.qty}</Text>}
              </Pressable>
            ))}
          </View>
        ))}
      </ScrollView>

      <BottomFade height={210} />
      <View style={{ position: 'absolute', left: 0, right: 0, bottom: BOTTOM, gap: 10 }}>
        <TranscriptStrip noteId={id} />
        <View style={{ flexDirection: 'row', alignItems: 'center', gap: 10, paddingHorizontal: 16 }}>
          <View style={[frost, { width: 52, height: 52, borderRadius: 26, alignItems: 'center', justifyContent: 'center' }]} accessibilityLabel="Type instead, coming later">
            <Text style={{ fontFamily: fonts.sansBold, fontSize: 16, color: 'rgba(25,56,130,0.45)' }}>aa</Text>
          </View>
          <TalkButton wide />
        </View>
      </View>

      <TopBar left={<ChipText back text={note.folder} onPress={pop} />} right={<ChipIcon name="more" label="Note menu" onPress={() => setMenu(true)} />} />
      <NoteMenu note={note} visible={menu} onClose={() => setMenu(false)} />
    </View>
  );
}

/** Spoken order unless sorted. Anything the sorter cannot place goes under "Others". */
function groupBy(items: Item[]): { title: string; items: Item[] }[] {
  const map = new Map<string, Item[]>();
  for (const i of items) {
    const k = i.section ?? sectionFor(i.name);
    if (!map.has(k)) map.set(k, []);
    map.get(k)!.push(i);
  }
  return SECTION_ORDER.filter((s) => map.has(s)).map((s) => ({ title: s === 'Other' ? 'Others' : s, items: map.get(s)! }));
}

function NoteMenu({ note, visible, onClose }: { note: Note; visible: boolean; onClose: () => void }) {
  const st = useStore.getState();
  const text = `${note.title}\n${note.list.items.map((i) => `${i.checked ? '[x]' : '[ ]'} ${i.name}${i.qty ? ` (${i.qty})` : ''}`).join('\n')}`;
  const row = (label: string, onPress: () => void, danger?: boolean) => (
    <Pressable onPress={() => { onClose(); onPress(); }} android_ripple={{ color: 'rgba(25,56,130,0.08)' }} style={{ minHeight: 50, paddingHorizontal: 18, justifyContent: 'center', borderBottomWidth: 1, borderColor: 'rgba(25,56,130,0.08)' }}>
      <Text style={{ fontFamily: fonts.sans, fontSize: 16, color: danger ? colors.live : colors.ink }}>{label}</Text>
    </Pressable>
  );
  return (
    <Sheet visible={visible} onClose={onClose}>
      <View style={[frost, { borderRadius: 18, overflow: 'hidden' }]}>
        {row(note.pinned ? 'Unpin note' : 'Pin note', () => { if (!st.togglePin(note.id)) Alert.alert('Three notes are pinned already'); })}
        {row('Share', () => { void Share.share({ message: text, title: note.title }); })}
        {row('Session log', async () => { const log = await readLog(); log ? void Share.share({ message: log, title: 'Xchilp session log' }) : Alert.alert('No sessions logged yet'); })}
        {row('Delete note', () => Alert.alert('Delete this note?', 'This cannot be undone.', [{ text: 'Cancel', style: 'cancel' }, { text: 'Delete', style: 'destructive', onPress: () => st.deleteNote(note.id) }]), true)}
      </View>
    </Sheet>
  );
}

// ---------- Folder, Recent, Search

export function FolderScreen({ name }: { name: string }) {
  const notes = useStore((s) => s.notes);
  const pop = useStore((s) => s.pop);
  const inside = useMemo(() => notes.filter((n) => n.folder === name).sort((a, b) => b.updatedAt - a.updatedAt), [notes, name]);
  const open = useRef(new Animated.Value(0)).current;
  useEffect(() => { Animated.spring(open, { toValue: 1, tension: 120, friction: 12, delay: 120, useNativeDriver: true }).start(); }, []);
  return (
    <View style={{ flex: 1, backgroundColor: colors.paper }}>
      <ScrollView showsVerticalScrollIndicator={false} contentContainerStyle={{ paddingTop: TOP + 52, paddingHorizontal: 16, paddingBottom: 170 + BOTTOM, alignItems: 'center' }}>
        <View style={{ alignSelf: 'stretch', flexDirection: 'row', alignItems: 'center', gap: 14, paddingHorizontal: 4, marginBottom: 18 }}>
          <FolderGlyph cards={inside.slice(0, 3).map((n) => ({ title: n.title, snippet: preview(n) }))} count={inside.length} size={88} open={open} />
          <View style={{ flex: 1, paddingTop: 12 }}>
            <Text numberOfLines={1} style={[H1, { fontSize: 34, lineHeight: 40, textAlign: 'left' }]}>{name}</Text>
            <Text style={[SUB, { marginTop: 2, textAlign: 'left' }]}>{inside.length ? `${inside.length} note${inside.length === 1 ? '' : 's'} · last changed ${shortWhen(inside[0].updatedAt).toLowerCase()}` : 'No notes yet'}</Text>
          </View>
        </View>
        <View style={{ alignSelf: 'stretch' }}>
          {inside.length ? <NoteRows notes={inside} /> : <Text style={{ fontFamily: fonts.sans, fontSize: 14, color: colors.inkSoft, textAlign: 'center', marginTop: 16 }}>Say “new list” to add one here.</Text>}
        </View>
      </ScrollView>
      <BottomFade />
      <View style={{ position: 'absolute', left: 0, right: 0, bottom: BOTTOM, gap: 10 }}>
        <TranscriptStrip />
        <View style={{ flexDirection: 'row', justifyContent: 'flex-end', paddingHorizontal: 16 }}><TalkButton /></View>
      </View>
      <TopBar left={<ChipText back text="Home" onPress={pop} />} right={<ChipIcon name="plus" label="New list in this folder" onPress={() => { ease(); useStore.getState().addNote(name); }} />} />
    </View>
  );
}

export function RecentScreen() {
  const notes = useStore((s) => s.notes);
  const pop = useStore((s) => s.pop);
  const push = useStore((s) => s.push);
  const [grid, setGrid] = useState(true);
  const all = useMemo(() => [...notes].sort((a, b) => b.updatedAt - a.updatedAt), [notes]);
  const toggle = (g: boolean) => { void Haptics.selectionAsync(); ease(); setGrid(g); };
  return (
    <View style={{ flex: 1, backgroundColor: colors.paper }}>
      <ScrollView showsVerticalScrollIndicator={false} contentContainerStyle={{ paddingTop: TOP + 56, paddingHorizontal: 16, paddingBottom: 60 + BOTTOM }}>
        <Text style={[H1, { fontSize: 30 }]}>Recent</Text>
        <Text style={[SUB, { marginBottom: 14 }]}>Every note, newest first</Text>
        {grid ? (
          <View style={{ flexDirection: 'row', flexWrap: 'wrap', justifyContent: 'space-between', rowGap: 10 }}>
            {all.map((n) => (
              <Press key={n.id} scale={0.97} onPress={() => push({ name: 'note', id: n.id })} outer={{ width: '48.5%' }}>
                <View style={{ minHeight: 170, padding: 12, borderRadius: 18, backgroundColor: colors.card, borderWidth: 1, borderColor: colors.rule, gap: 5 }}>
                  <View style={{ flexDirection: 'row', justifyContent: 'space-between' }}>
                    <Text style={{ fontFamily: fonts.sans, fontSize: 10.5, color: colors.inkSoft }}>{n.folder}</Text>
                    <Text style={{ fontFamily: fonts.sans, fontSize: 10.5, color: colors.inkSoft }}>{shortWhen(n.updatedAt)}</Text>
                  </View>
                  <Text numberOfLines={1} style={{ fontFamily: fonts.serifBold, fontSize: 15, color: colors.ink }}>{n.title}</Text>
                  <View style={{ flex: 1, gap: 2 }}>
                    {n.list.items.slice(0, 9).map((it) => (
                      <Text key={it.id} numberOfLines={1} style={{ fontFamily: fonts.sans, fontSize: 10, color: it.checked ? colors.inkSoft : colors.ink, textDecorationLine: it.checked ? 'line-through' : 'none' }}>{it.checked ? '●' : '○'}  {it.name}</Text>
                    ))}
                  </View>
                  <Text style={{ fontFamily: fonts.sans, fontSize: 10.5, color: colors.inkSoft }}>{n.list.items.length ? `${doneCount(n)} of ${n.list.items.length}` : 'Empty'}</Text>
                </View>
              </Press>
            ))}
          </View>
        ) : <NoteRows notes={all} />}
      </ScrollView>
      <TopBar
        left={<ChipText back text="Home" onPress={pop} />}
        right={
          <View style={[frost, { borderRadius: 14, padding: 2 }]}>
            {([['list', false], ['grid', true]] as const).map(([icon, g]) => (
              <Pressable key={icon} onPress={() => toggle(g)} accessibilityLabel={g ? 'Box view' : 'List view'} style={{ width: 32, height: 26, borderRadius: 10, alignItems: 'center', justifyContent: 'center', backgroundColor: grid === g ? colors.ink : 'transparent' }}>
                <Icon name={icon} size={13} width={2.2} color={grid === g ? colors.paper : colors.ink} />
              </Pressable>
            ))}
          </View>
        }
      />
    </View>
  );
}

export function SearchScreen() {
  const kb = useKeyboard();
  const notes = useStore((s) => s.notes);
  const pop = useStore((s) => s.pop);
  const push = useStore((s) => s.push);
  const spoken = useStore((s) => s.searchQuery);
  const [query, setQuery] = useState(spoken);
  useEffect(() => { setQuery(spoken); }, [spoken]);
  const hits = useMemo(() => {
    const q = tokens(query);
    if (!q.length) return [];
    return notes.flatMap((n) => n.list.items.filter((it) => { const t = tokens(it.name); return q.every((w) => t.some((x) => x.startsWith(w))); }).map((it) => ({ key: n.id + it.id, note: n, line: it.name })));
  }, [query, notes]);
  return (
    <View style={{ flex: 1, backgroundColor: colors.paper }}>
      <ScrollView keyboardShouldPersistTaps="handled" showsVerticalScrollIndicator={false} contentContainerStyle={{ paddingTop: TOP + 56, paddingHorizontal: 20, paddingBottom: 140 + BOTTOM, gap: 10 }}>
        <Text style={[H1, { fontSize: 28 }]}>{query ? `“${query}”` : 'What are you looking for?'}</Text>
        <Text style={SUB}>{query ? (hits.length ? `${hits.length} line${hits.length === 1 ? '' : 's'} found` : 'No lines found') : 'Type or say a word you remember.'}</Text>
        {hits.map((h) => (
          <Press key={h.key} scale={0.98} onPress={() => push({ name: 'note', id: h.note.id })} style={[frost, { borderRadius: 18, padding: 14, gap: 6 }]}>
            <View style={{ flexDirection: 'row', justifyContent: 'space-between' }}>
              <Text style={{ fontFamily: fonts.sans, fontSize: 12.5, color: colors.inkSoft }}>{h.note.folder}</Text>
              <Text style={{ fontFamily: fonts.sans, fontSize: 12.5, color: colors.inkSoft }}>{shortWhen(h.note.updatedAt)}</Text>
            </View>
            <Text style={{ fontFamily: fonts.serif, fontSize: 18, color: colors.ink }}>{h.line}</Text>
            <Text style={{ fontFamily: fonts.sans, fontSize: 12.5, color: colors.inkSoft }}>{h.note.title}</Text>
          </Press>
        ))}
      </ScrollView>
      <View style={{ position: 'absolute', left: 0, right: 0, bottom: kb > 0 ? kb + 10 : BOTTOM, gap: 10 }}>
        <TranscriptStrip />
        <View style={{ flexDirection: 'row', alignItems: 'center', gap: 10, paddingHorizontal: 16 }}>
          <View style={[frost, { flex: 1, height: 48, borderRadius: 24, flexDirection: 'row', alignItems: 'center', gap: 10, paddingHorizontal: 16 }]}>
            <Icon name="search" size={18} color={colors.inkSoft} />
            <TextInput value={query} onChangeText={setQuery} placeholder="Search anything" placeholderTextColor={colors.inkSoft} autoFocus={!spoken} autoCorrect={false} returnKeyType="search" style={{ flex: 1, fontFamily: fonts.sans, fontSize: 16, color: colors.ink, padding: 0 }} />
          </View>
          <TalkButton />
        </View>
      </View>
      <TopBar left={<ChipText back text="Home" onPress={pop} />} />
    </View>
  );
}

// ---------- sheets

/** Rises from the bottom: side gaps, rounded top corners, square bottom corners, no gap below. */
function Sheet({ visible, onClose, children }: { visible: boolean; onClose: () => void; children: React.ReactNode }) {
  const kb = useKeyboard();
  const v = useRef(new Animated.Value(0)).current;
  useEffect(() => { if (visible) { v.setValue(0); Animated.spring(v, { toValue: 1, tension: 160, friction: 20, useNativeDriver: true }).start(); } }, [visible]);
  return (
    <Modal visible={visible} transparent statusBarTranslucent animationType="none" onRequestClose={onClose}>
      <Animated.View style={{ flex: 1, backgroundColor: 'rgba(18,30,66,0.28)', opacity: v }}>
        <Pressable style={{ flex: 1 }} onPress={onClose} accessibilityLabel="Close" />
      </Animated.View>
      <Animated.View style={{ position: 'absolute', left: 10, right: 10, bottom: kb, backgroundColor: colors.paper, borderTopLeftRadius: 28, borderTopRightRadius: 28, paddingHorizontal: 18, paddingTop: 10, paddingBottom: BOTTOM + 16, elevation: 24, transform: [{ translateY: v.interpolate({ inputRange: [0, 1], outputRange: [420, 0] }) }] }}>
        <View style={{ alignSelf: 'center', width: 36, height: 4, borderRadius: 2, backgroundColor: 'rgba(25,56,130,0.2)', marginBottom: 12 }} />
        {children}
      </Animated.View>
    </Modal>
  );
}

function NewFolderSheet({ visible, onClose }: { visible: boolean; onClose: () => void }) {
  const [name, setName] = useState('');
  const open = useRef(new Animated.Value(0)).current;
  useEffect(() => { if (visible) { setName(''); open.setValue(0); Animated.spring(open, { toValue: 1, tension: 120, friction: 11, delay: 150, useNativeDriver: true }).start(); } }, [visible]);
  const create = () => { if (!name.trim()) return; ease(); useStore.getState().addFolder(name); void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success); onClose(); };
  return (
    <Sheet visible={visible} onClose={onClose}>
      <Text style={[H1, { fontSize: 26 }]}>New folder</Text>
      <View style={{ alignItems: 'center', marginTop: 6 }}><FolderGlyph cards={[]} count={0} size={116} open={open} /></View>
      <Text style={[SUB, { marginTop: 10, marginLeft: 4, marginBottom: 6 }]}>Name</Text>
      <TextInput value={name} onChangeText={setName} placeholder="Recipes" placeholderTextColor="#9A958B" autoFocus returnKeyType="done" onSubmitEditing={create} style={[frost, { height: 50, borderRadius: 16, paddingHorizontal: 16, fontFamily: fonts.sans, fontSize: 17, color: colors.ink }]} />
      <Text style={[SUB, { marginTop: 8, marginLeft: 4 }]}>Or hold the talk button and say “new folder, Recipes”.</Text>
      <View style={{ flexDirection: 'row', gap: 10, marginTop: 16 }}>
        <View style={{ flex: 1 }}><Press onPress={onClose} scale={0.97} style={[frost, { height: 52, borderRadius: 26, alignItems: 'center', justifyContent: 'center' }]}><Text style={{ fontFamily: fonts.sansBold, fontSize: 16, color: colors.ink }}>Cancel</Text></Press></View>
        <View style={{ flex: 1 }}><Press onPress={create} scale={0.97} disabled={!name.trim()} style={{ height: 52, borderRadius: 26, alignItems: 'center', justifyContent: 'center', backgroundColor: colors.ink }}><Text style={{ fontFamily: fonts.sansBold, fontSize: 16, color: colors.paper }}>Create</Text></Press></View>
      </View>
    </Sheet>
  );
}

function SettingsSheet({ visible, onClose }: { visible: boolean; onClose: () => void }) {
  const mode = useStore((s) => s.mode);
  const dl = useStore((s) => s.download);
  const notes = useStore((s) => s.notes);
  const st = useStore.getState();
  const choose = (m: Mode) => {
    void Haptics.selectionAsync();
    if (m === 'cloud') { st.set({ mode: 'cloud' }); return; }
    if (dl.state === 'ready') st.set({ mode: 'device' }); else void startDeviceSetup();
  };
  const deviceLine = dl.state === 'ready' ? 'Downloaded. Works with no connection'
    : dl.state === 'downloading' ? `Downloading, ${Math.round(dl.pct * 100)}% of ${gb(totalMb())}. Cloud is used meanwhile`
    : dl.state === 'loading' ? 'Loading into memory'
    : dl.state === 'error' ? `Download failed: ${dl.error}. Tap to try again`
    : `One download of ${gb(totalMb())}, then no connection needed`;
  const option = (m: Mode, icon: 'cloud' | 'phone', title: string, line: string) => (
    <Pressable onPress={() => choose(m)} android_ripple={{ color: 'rgba(25,56,130,0.08)' }} style={{ flexDirection: 'row', alignItems: 'center', gap: 12, paddingHorizontal: 16, paddingVertical: 12, minHeight: 60, borderBottomWidth: m === 'cloud' ? 1 : 0, borderColor: 'rgba(25,56,130,0.08)' }}>
      <Icon name={icon} size={20} width={1.8} />
      <View style={{ flex: 1 }}>
        <Text style={{ fontFamily: fonts.sansBold, fontSize: 15, color: colors.ink }}>{title}</Text>
        <Text style={{ fontFamily: fonts.sans, fontSize: 12.5, color: colors.inkSoft, marginTop: 1 }}>{line}</Text>
      </View>
      <View style={{ width: 22, height: 22, borderRadius: 11, borderWidth: 1.5, borderColor: colors.ink, alignItems: 'center', justifyContent: 'center', backgroundColor: mode === m ? colors.ink : 'transparent' }}>
        {mode === m && <Icon name="check" size={13} width={2.8} color={colors.paper} />}
      </View>
    </Pressable>
  );
  const exportAll = () => void Share.share({ title: 'Xchilp notes', message: notes.map((n) => `# ${n.title} (${n.folder})\n${n.list.items.map((i) => `${i.checked ? '[x]' : '[ ]'} ${i.name}`).join('\n')}`).join('\n\n') || 'No notes yet' });
  return (
    <Sheet visible={visible} onClose={onClose}>
      <Text style={[H1, { fontSize: 26, marginBottom: 10 }]}>Settings</Text>
      <SectionHeading icon="mic" text="Where Xchilp listens and thinks" />
      <View style={[frost, { borderRadius: 18, overflow: 'hidden' }]}>
        {option('cloud', 'cloud', 'Cloud', 'Ready now. Needs a connection; what you say is sent to be written down')}
        {option('device', 'phone', 'On this phone', deviceLine)}
      </View>
      {dl.state === 'downloading' && <View style={{ height: 4, borderRadius: 2, backgroundColor: 'rgba(25,56,130,0.16)', marginTop: 10, overflow: 'hidden' }}><View style={{ height: 4, width: `${Math.round(dl.pct * 100)}%`, backgroundColor: colors.ink }} /></View>}
      <View style={{ height: 16 }} />
      <SectionHeading icon="folder" text="Your notes" />
      <View style={[frost, { borderRadius: 18, overflow: 'hidden' }]}>
        <Pressable onPress={exportAll} android_ripple={{ color: 'rgba(25,56,130,0.08)' }} style={{ minHeight: 50, paddingHorizontal: 16, justifyContent: 'center', borderBottomWidth: 1, borderColor: 'rgba(25,56,130,0.08)' }}><Text style={{ fontFamily: fonts.sans, fontSize: 15, color: colors.ink }}>Export all notes</Text></Pressable>
        <Pressable onPress={() => Alert.alert('Delete every note?', 'This removes all notes from this phone and cannot be undone.', [{ text: 'Cancel', style: 'cancel' }, { text: 'Delete all', style: 'destructive', onPress: () => { st.deleteAll(); onClose(); } }])} android_ripple={{ color: 'rgba(217,72,43,0.1)' }} style={{ minHeight: 50, paddingHorizontal: 16, justifyContent: 'center' }}><Text style={{ fontFamily: fonts.sans, fontSize: 15, color: colors.live }}>Delete all notes</Text></Pressable>
      </View>
    </Sheet>
  );
}
