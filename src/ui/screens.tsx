import React, { useEffect, useMemo, useRef, useState } from 'react';
import { Alert, Animated, Dimensions, Keyboard, LayoutAnimation, Modal, Platform, Pressable, ScrollView, Share, Text, TextInput, UIManager, View } from 'react-native';
import * as Haptics from 'expo-haptics';
import { colors, fonts } from './theme';
import { useStore, doneCount, preview, shortWhen, isWritten, linesOf, paragraphs, poemLines, wordCount, plainText, type Mode, type Note } from '../store';
import { SmallStack, Stack, StackSprite } from './stack';
import { NotePages, PinnedRows } from './pages';
import { BottomBar, EditChip, NoteGrid, SelectAllChip, ViewSwitch } from './cards';
import { ComposeHost, MicKey } from './compose';
import { Slide } from './bloom';
import { useVoice } from '../engine/voice';
import { BackChip, BottomFade, calm, ChipIcon, frost, Icon, Press, Rise, SectionHeading, SeeAll, TOP, BOTTOM, useKeyboard, TopBar, TranscriptStrip } from './parts';
import { SECTION_ORDER, sectionFor } from '../core/sections';
import { tokens } from '../core/fuzzy';
import { startDeviceSetup, totalMb } from '../engine/setup';
import { readLog } from '../log';
import type { Item } from '../core/types';

if (Platform.OS === 'android' && UIManager.setLayoutAnimationEnabledExperimental) UIManager.setLayoutAnimationEnabledExperimental(true);
const ease = () => LayoutAnimation.configureNext(LayoutAnimation.create(280, 'easeInEaseOut', 'opacity'));

const H1 = { fontFamily: fonts.serifBold, fontSize: 32, lineHeight: 38, color: colors.text } as const;
const lower = (s: string) => (/^(Today|Yesterday)$/.test(s) ? s.toLowerCase() : s);
/** The newest note's own lines, for the front page of a folder's stack. */
const frontPage = (n?: Note) => ({ title: n?.title ?? '', lines: n ? linesOf(n).slice(0, 8) : [] });
const SUB = { fontFamily: fonts.sans, fontSize: 13, color: colors.inkSoft } as const;
const gb = (mb: number) => (mb >= 1000 ? `${(mb / 1000).toFixed(1)} GB` : `${Math.round(mb)} MB`);

// ---------- Home

export function Home() {
  const notes = useStore((s) => s.notes);
  const push = useStore((s) => s.push);
  const folderList = useStore((s) => s.folderList);
  const folderNames = useStore((s) => s.folders);
  const newFolder = useStore((s) => s.newFolderOpen);
  const setNewFolder = (v: boolean) => useStore.getState().set({ newFolderOpen: v });
  const [settings, setSettings] = useState(false);

  const newest = useMemo(() => [...notes].sort((a, b) => b.updatedAt - a.updatedAt), [notes]);
  const pinned = newest.filter((n) => n.pinned).slice(0, 3);
  const recent = newest.filter((n) => !n.pinned).slice(0, 6);
  const allFolders = useMemo(() => folderList(), [notes, folderNames]);
  return (
    <View style={{ flex: 1 }}>
    <ComposeHost>
      <ScrollView showsVerticalScrollIndicator={false} contentContainerStyle={{ paddingTop: TOP + 50, paddingBottom: 170 + BOTTOM }}>
        {pinned.length > 0 && (
          <Rise order={0} style={{ paddingHorizontal: 20 }}>
            <SectionHeading icon="pin" text="Pinned" />
            <PinnedRows notes={pinned} />
          </Rise>
        )}
        <Rise order={1} style={{ marginTop: 14 }}>
          <View style={{ paddingLeft: 20, paddingRight: 14 }}><SectionHeading icon="clock" text="Recent notes" right={<SeeAll onPress={() => push({ name: 'recent' })} />} /></View>
          {recent.length ? <NotePages notes={recent} /> : (
            <View style={[frost, { borderRadius: 20, padding: 16, marginHorizontal: 16 }]}>
              <Text style={{ fontFamily: fonts.sans, fontSize: 14, color: colors.inkSoft }}>Nothing yet. Tap New note and say it.</Text>
            </View>
          )}
        </Rise>
        <Rise order={2} style={{ marginTop: 4 }}>
          <View style={{ paddingLeft: 20, paddingRight: 14 }}><SectionHeading icon="stack" text={`Stacks (${allFolders.length})`} right={<SeeAll onPress={() => push({ name: 'folders' })} />} /></View>
          <View style={{ marginTop: 6, paddingHorizontal: 16 }}><SmallFolders folders={allFolders.slice(0, 5)} newest={newest} /></View>
        </Rise>
      </ScrollView>

      <BottomFade />
      <BottomBar />

      <TopBar
        left={<ChipIcon name="gear" label="Settings" onPress={() => setSettings(true)} />}
        right={<><EditChip /><ChipIcon name="stackPlus" label="New stack" onPress={() => setNewFolder(true)} /></>}
      />
    </ComposeHost>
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
  const [typing, setTyping] = useState(() => useStore.getState().wantsKeyboard);
  const [draft, setDraft] = useState('');
  // Just made from what was said: its lines rise into place once.
  const [fresh, setFresh] = useState(() => useStore.getState().freshId === id);
  const field = useRef<React.ComponentRef<typeof TextInput>>(null);
  const scroll = useRef<React.ComponentRef<typeof ScrollView>>(null);
  const kb = useKeyboard();
  const { toggle, release } = useVoice();
  const phase = useStore((s) => s.phase);
  const live = useStore((s) => s.live);
  const listening = phase === 'listening';
  // Words land with a short settle, not a jump. The change is prepared before it is drawn.
  const size = (note?.list.items.length ?? 0) + (note?.body?.length ?? 0);
  const last = useRef(size);
  if (last.current !== size) { if (size > last.current) setTimeout(() => scroll.current?.scrollToEnd({ animated: true }), 60); last.current = size; ease(); }
  useEffect(() => { if (listening || kb > 0) setTimeout(() => scroll.current?.scrollToEnd({ animated: true }), 80); }, [listening, kb > 0]);
  useEffect(() => {
    const done = setTimeout(() => setFresh(false), 900);
    if (!useStore.getState().wantsKeyboard) return () => clearTimeout(done);
    useStore.getState().set({ wantsKeyboard: false });
    const t = setTimeout(() => field.current?.focus(), 120);
    return () => { clearTimeout(t); clearTimeout(done); };
  }, []);
  // Putting the keyboard away with the system button also ends typing.
  const up = useRef(false);
  useEffect(() => { if (up.current && kb === 0 && !draft) { ease(); setTyping(false); } up.current = kb > 0; }, [kb]);
  if (!note) return null;
  const startTyping = () => { void Haptics.selectionAsync(); ease(); setTyping(true); setTimeout(() => field.current?.focus(), 60); };
  const stopTyping = () => { up.current = false; Keyboard.dismiss(); setDraft(''); ease(); setTyping(false); };
  const enter = () => { const t = draft; setDraft(''); if (t.trim()) { useStore.getState().typed(id, t); void Haptics.selectionAsync(); } };

  const written = isWritten(note);
  const items = written ? [] : note.list.items;
  const sorted = note.list.grouped;
  const lines = note.kind === 'poem' ? poemLines(note) : [];
  const paras = note.kind === 'text' ? paragraphs(note) : [];
  const words = wordCount(note);
  const lineCount = lines.filter(Boolean).length;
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
      <ScrollView ref={scroll} keyboardShouldPersistTaps="handled" showsVerticalScrollIndicator={false} contentContainerStyle={{ paddingTop: TOP + 54, paddingHorizontal: 20, paddingBottom: (kb > 0 ? kb + 80 : 150) + BOTTOM }}>
        <Text style={H1}>{note.title}</Text>
        <View style={{ flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', marginTop: 2, marginBottom: 12, minHeight: 30 }}>
          <Text style={SUB}>{note.kind === 'poem' ? (lineCount ? `${when} · ${lineCount} line${lineCount === 1 ? '' : 's'}` : `${when} · empty`) : note.kind === 'text' ? (words ? `${when} · ${words} word${words === 1 ? '' : 's'}` : `${when} · empty`) : items.length ? `${when} · ${items.length} item${items.length === 1 ? '' : 's'}, ${doneCount(note)} done` : `${when} · empty`}</Text>
          {items.length > 0 && (
            <Press onPress={sort} label={sorted ? 'Sorted' : 'Sort'} style={{ height: 30, borderRadius: 15, paddingHorizontal: 12, flexDirection: 'row', alignItems: 'center', gap: 5, backgroundColor: sorted ? colors.ink : 'rgba(255,255,255,0.6)', borderWidth: 1, borderColor: sorted ? colors.ink : 'rgba(25,56,130,0.18)' }}>
              <Icon name={sorted ? 'check' : 'sort'} size={12} width={2.4} color={sorted ? colors.paper : colors.ink} />
              <Text style={{ fontFamily: fonts.sansBold, fontSize: 13, color: sorted ? colors.paper : colors.ink }}>{sorting ? 'Sorting' : sorted ? 'Sorted' : 'Sort'}</Text>
            </Press>
          )}
        </View>

        {/* Plain text: paragraphs in Newsreader. A poem: its own lines, in italic, with a gap between verses. */}
        {paras.map((p, i) => <Text key={i} style={{ fontFamily: fonts.serif, fontSize: 19, lineHeight: 29, color: colors.text, marginBottom: 18 }}>{p}</Text>)}
        {lines.map((l, i) => l ? <Text key={i} style={{ fontFamily: fonts.serifItalic, fontSize: 19, lineHeight: 31, color: colors.text }}>{l}</Text> : <View key={i} style={{ height: 22 }} />)}

        {items.length === 0 && !words && !listening && !typing && (
          <View style={{ marginTop: 40, gap: 4 }}>
            <Text style={{ fontFamily: fonts.serif, fontSize: 22, color: colors.text }}>Tap the mic and say it.</Text>
            <Text style={{ fontFamily: fonts.sans, fontSize: 15, color: colors.inkSoft }}>A list, a line, a whole poem.</Text>
          </View>
        )}

        {groups.map((g) => (
          <View key={g.title || 'all'}>
            {!!g.title && <Text style={[SUB, { marginTop: 14, marginBottom: 2 }]}>{g.title}</Text>}
            {g.items.map((it, i) => (
              <Rise key={it.id} still={!fresh} order={Math.min(i, 3) + 1} far={18}>
              <Pressable onPress={() => { void Haptics.selectionAsync(); ease(); useStore.getState().toggleItem(id, it.id); }} style={{ flexDirection: 'row', alignItems: 'center', gap: 12, minHeight: 48, borderBottomWidth: i < g.items.length - 1 ? 1 : 0, borderColor: colors.rule }}>
                <View style={{ width: 22, height: 22, borderRadius: 11, borderWidth: 1.5, borderColor: it.checked ? colors.inkSoft : colors.ink, backgroundColor: it.checked ? colors.inkSoft : 'transparent', alignItems: 'center', justifyContent: 'center' }}>
                  {it.checked && <Icon name="check" size={13} width={2.8} color={colors.paper} />}
                </View>
                <Text style={{ flex: 1, fontFamily: fonts.serif, fontSize: 19, color: it.checked ? colors.inkSoft : colors.text, textDecorationLine: it.checked ? 'line-through' : 'none' }}>{it.name}</Text>
                {!!it.qty && <Text style={SUB}>{it.qty}</Text>}
              </Pressable>
              </Rise>
            ))}
          </View>
        ))}
        {listening && (
          // A red dot marks where the words are landing.
          <View style={{ flexDirection: 'row', alignItems: 'center', gap: 10, minHeight: 48 }}>
            <View style={{ width: 7, height: 7, borderRadius: 4, backgroundColor: colors.live }} />
            <Text style={{ flex: 1, fontFamily: note.kind === 'poem' ? fonts.serifItalic : fonts.serif, fontSize: 19, lineHeight: 27, color: colors.inkSoft }}>{live || 'Listening'}</Text>
          </View>
        )}
        {typing && (
          <TextInput ref={field} value={draft} onChangeText={setDraft} onSubmitEditing={enter} submitBehavior="submit" returnKeyType="next" placeholder={written ? 'Type, then return' : 'Type an item, then return'} placeholderTextColor="#9A958B" accessibilityLabel="Type an item" style={{ height: 50, borderRadius: 16, marginTop: 14, paddingHorizontal: 16, paddingVertical: 0, fontFamily: fonts.sans, fontSize: 17, color: colors.text, backgroundColor: colors.card, borderWidth: 1.5, borderColor: colors.ink }} />
        )}
      </ScrollView>

      <BottomFade height={kb > 0 ? kb + 40 : 150} />
      <View pointerEvents="box-none" style={{ position: 'absolute', left: 0, right: 0, bottom: kb > 0 ? kb + 10 : BOTTOM, gap: 10 }}>
        <TranscriptStrip noteId={id} />
        <View pointerEvents="box-none" style={{ flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', paddingHorizontal: 16 }}>
          <Press onPress={typing ? stopTyping : startTyping} label={typing ? 'Hide the keyboard' : 'Type instead'} scale={0.9} style={{ width: 44, height: 44, borderRadius: 22, alignItems: 'center', justifyContent: 'center', backgroundColor: '#FFFFFF', elevation: 3, shadowColor: colors.ink }}>
            <Icon name={typing ? 'keyboard' : 'pencil'} size={19} width={1.9} />
          </Press>
          <MicKey
            face={listening ? 'stop' : 'mic'}
            label={listening ? 'Stop' : phase !== 'idle' ? 'One moment' : 'Keep talking'}
            disabled={phase === 'transcribing' || phase === 'thinking'}
            tap={() => { if (typing) stopTyping(); toggle(); }}
            hold={() => { if (typing) stopTyping(); if (!listening) toggle(); }}
            letGo={release}
          />
        </View>
      </View>

      <TopBar left={<BackChip onPress={pop} />} right={<ChipIcon name="more" label="Note menu" onPress={() => setMenu(true)} />} />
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
  const text = plainText(note);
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

/** Large Newsreader title in cool black with a grey line under it, about 94pt from the top of the screen. */
function PageTitle({ title, sub }: { title: string; sub: string }) {
  return (
    <View style={{ paddingHorizontal: 4, paddingBottom: 20 }}>
      <Text numberOfLines={1} style={[H1, { fontSize: 34, lineHeight: 40 }]}>{title}</Text>
      <Text style={{ fontFamily: fonts.sans, fontSize: 15, lineHeight: 20, color: colors.inkSoft, marginTop: 2 }}>{sub}</Text>
    </View>
  );
}

/** One folder: the stack opening beside its name, then its notes as boxes or as a list. */
export function FolderScreen({ name }: { name: string }) {
  const notes = useStore((s) => s.notes);
  const pop = useStore((s) => s.pop);
  const view = useStore((s) => s.folderView);
  const inside = useMemo(() => notes.filter((n) => n.folder === name).sort((a, b) => b.updatedAt - a.updatedAt), [notes, name]);
  return (
    <View style={{ flex: 1 }}>
    <ComposeHost>
      <ScrollView showsVerticalScrollIndicator={false} contentContainerStyle={{ paddingTop: TOP + 50, paddingHorizontal: 16, paddingBottom: 170 + BOTTOM }}>
        <View style={{ flexDirection: 'row', alignItems: 'center', gap: 10, paddingHorizontal: 4, paddingBottom: 16 }}>
          <StackSprite />
          <View style={{ width: 1, height: 30, backgroundColor: colors.rule }} />
          <View style={{ flex: 1 }}>
            <Text numberOfLines={1} style={[H1, { fontSize: 30, lineHeight: 34 }]}>{name}</Text>
            <Text style={[SUB, { marginTop: 2 }]}>{inside.length ? `${inside.length} note${inside.length === 1 ? '' : 's'} · last changed ${lower(shortWhen(inside[0].updatedAt))}` : 'No notes yet'}</Text>
          </View>
        </View>
        {inside.length ? <NoteGrid notes={inside} view={view} /> : <Text style={{ fontFamily: fonts.sans, fontSize: 14, color: colors.inkSoft, textAlign: 'center', marginTop: 16 }}>Say “new list” to add one here.</Text>}
      </ScrollView>
      <BottomFade />
      <BottomBar />
      <TopBar left={<BackChip onPress={pop} />} right={<><EditChip /><ViewSwitch view={view} onChange={(v) => { ease(); useStore.getState().set({ folderView: v }); }} /></>} />
    </ComposeHost>
    </View>
  );
}

/** Every note, newest first, as boxes two to a row or as a list. */
export function RecentScreen() {
  const notes = useStore((s) => s.notes);
  const pop = useStore((s) => s.pop);
  const view = useStore((s) => s.recentView);
  const all = useMemo(() => [...notes].sort((a, b) => b.updatedAt - a.updatedAt), [notes]);
  return (
    <View style={{ flex: 1 }}>
    <ComposeHost>
      <ScrollView showsVerticalScrollIndicator={false} contentContainerStyle={{ paddingTop: TOP + 64, paddingHorizontal: 16, paddingBottom: 170 + BOTTOM }}>
        <PageTitle title="Recent notes" sub="Every note, newest first" />
        <NoteGrid notes={all} view={view} />
      </ScrollView>
      <BottomFade />
      <BottomBar />
      <TopBar left={<BackChip onPress={pop} />} right={<><EditChip /><ViewSwitch view={view} onChange={(v) => { ease(); useStore.getState().set({ recentView: v }); }} /></>} />
    </ComposeHost>
    </View>
  );
}

/** Folders three to a row, on Home and in Edit folders. The first column's band starts on the page's left margin,
 *  the third one's ends on the right margin, and the middle one is centred. In edit mode a tap selects. */
function SmallFolders({ folders, newest, editing }: { folders: { name: string; count: number; latest: number }[]; newest: Note[]; editing?: boolean }) {
  const push = useStore((s) => s.push);
  const selected = useStore((s) => s.selected);
  const st = useStore.getState();
  const W = Dimensions.get('window').width - 32;
  const x = [-20, (W - 132) / 2, W - 112];
  // The drawing, the name and, on Home, the day it last changed, then the gap to the next row.
  const row = editing ? 148 + 20 : 165 + 18;
  return (
    <View style={{ height: Math.ceil(folders.length / 3) * row }}>
      {folders.map((f, i) => {
        const front = frontPage(newest.find((n) => n.folder === f.name));
        const on = !!editing && selected.includes(f.name);
        return (
          <View key={f.name} pointerEvents="box-none" style={{ position: 'absolute', left: x[i % 3], top: Math.floor(i / 3) * row, width: 132 }}>
            <Press scale={0.95} label={`${f.name}, ${f.count} notes${on ? ', selected' : ''}`} onPress={() => { void Haptics.selectionAsync(); if (editing) st.toggleSelected(f.name); else push({ name: 'folder', folder: f.name }); }} style={{ width: 132, alignItems: 'center' }}>
              <SmallStack title={front.title} lines={front.lines} count={f.count} band={st.bandOf(f.name)} selected={on} />
              <Text numberOfLines={1} style={{ fontFamily: fonts.sansBold, fontSize: 15, lineHeight: 18, color: colors.text, marginTop: 3, maxWidth: 116 }}>{f.name}</Text>
              {!editing && <Text style={{ fontFamily: fonts.sans, fontSize: 13, lineHeight: 16, color: colors.inkSoft, marginTop: 1 }}>{f.latest ? shortWhen(f.latest) : 'Empty'}</Text>}
            </Press>
          </View>
        );
      })}
    </View>
  );
}

/** Every folder as a banded stack, two to a row, with its name and the day it last changed. */
export function FoldersScreen() {
  const notes = useStore((s) => s.notes);
  const folderNames = useStore((s) => s.folders);
  const pop = useStore((s) => s.pop);
  const push = useStore((s) => s.push);
  const st = useStore.getState();
  const editing = useStore((s) => s.editing);
  const made = useStore((s) => s.made);
  const [renaming, setRenaming] = useState<string | null>(null);
  const folders = useMemo(() => st.folderList(), [notes, folderNames, made]);
  const newest = useMemo(() => [...notes].sort((a, b) => b.updatedAt - a.updatedAt), [notes]);
  // The band is 112 of the drawing's 160 points wide and starts 24 in. Two stacks are sized
  // so the left band starts on the left page margin and the right band ends on the right one.
  const W = Dimensions.get('window').width;
  const u = Math.min(1.5, (W - 40 - 36) / 224);
  const size = 160 * u;
  return (
    <View style={{ flex: 1 }}>
    <ComposeHost>
      <ScrollView showsVerticalScrollIndicator={false} contentContainerStyle={{ paddingTop: TOP + 64, paddingBottom: 170 + BOTTOM }}>
        <View style={{ paddingHorizontal: 16 }}><PageTitle title="Stacks" sub={editing ? 'Tap stacks to select them' : `${folders.length} stack${folders.length === 1 ? '' : 's'}`} /></View>
        {editing ? <Rise key="edit" far={0} style={{ paddingHorizontal: 16 }}><SmallFolders folders={folders} newest={newest} editing /></Rise> : (
        <Rise key="all" far={0} style={{ flexDirection: 'row', flexWrap: 'wrap', rowGap: 18 }}>
          {folders.map((f, i) => {
            const front = frontPage(newest.find((n) => n.folder === f.name));
            return (
              <Press key={f.name} scale={0.97} label={`${f.name}, ${f.count} notes`} onPress={() => push({ name: 'folder', folder: f.name })} outer={{ width: W / 2 }} style={{ alignItems: 'center', gap: 2, width: size, marginLeft: i % 2 === 0 ? 20 - 24 * u : W / 2 - 20 - 136 * u }}>
                <Stack title={front.title} lines={front.lines} count={f.count} band={st.bandOf(f.name)} size={size} />
                <View style={{ alignItems: 'center', marginTop: 2, marginBottom: 0 }}>
                  <Text numberOfLines={1} style={{ fontFamily: fonts.sansBold, fontSize: 16, lineHeight: 19, color: colors.text }}>{f.name}</Text>
                  <Text style={{ fontFamily: fonts.sans, fontSize: 13, lineHeight: 16, color: colors.inkSoft, marginTop: 1 }}>{f.latest ? shortWhen(f.latest) : 'Empty'}</Text>
                </View>
              </Press>
            );
          })}
        </Rise>
        )}
      </ScrollView>
      <BottomFade />
      <BottomBar folders onRename={setRenaming} />
      <TopBar
        left={editing ? <SelectAllChip ids={folders.map((f) => f.name)} /> : <BackChip onPress={pop} />}
        right={<><EditChip />{!editing && <ChipIcon name="stackPlus" label="New stack" onPress={() => st.set({ newFolderOpen: true })} />}</>}
      />
    </ComposeHost>
      <NewFolderSheetHost />
      <RenameSheet name={renaming} onClose={() => setRenaming(null)} />
    </View>
  );
}

function NewFolderSheetHost() {
  const open = useStore((s) => s.newFolderOpen);
  return <NewFolderSheet visible={open} onClose={() => useStore.getState().set({ newFolderOpen: false })} />;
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
    return notes.flatMap((n) => linesOf(n).filter((l) => { const t = tokens(l); return q.every((w) => t.some((x) => x.startsWith(w))); }).map((l, i) => ({ key: n.id + i, note: n, line: l })));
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
            <Text style={{ fontFamily: fonts.serif, fontSize: 18, color: colors.text }}>{h.line}</Text>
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
        </View>
      </View>
      <TopBar left={<BackChip onPress={pop} />} />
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
      <Animated.View style={{ position: 'absolute', left: 8, right: 8, bottom: kb, backgroundColor: '#FBFAF6', borderTopLeftRadius: 38, borderTopRightRadius: 38, paddingHorizontal: 20, paddingTop: 10, paddingBottom: BOTTOM + 16, elevation: 24, transform: [{ translateY: v.interpolate({ inputRange: [0, 1], outputRange: [420, 0] }) }] }}>
        <View style={{ alignSelf: 'center', width: 36, height: 4, borderRadius: 2, backgroundColor: 'rgba(25,56,130,0.2)', marginBottom: 12 }} />
        {children}
      </Animated.View>
    </Modal>
  );
}

/** The plain stack with its band sliding down three times, then the name written on it. */
function FolderSlide({ rest, name }: { rest: number; name: string }) {
  const v = useRef(new Animated.Value(calm ? 1 : 0)).current;
  const first = useRef(rest).current;
  useEffect(() => { if (!calm) Animated.timing(v, { toValue: 1, delay: 2320, duration: 300, useNativeDriver: true }).start(); }, []);
  return (
    <View style={{ width: 160, height: 160 }}>
      <Slide rest={[0, 10, 20, 30, 36][first]} calm={calm} style={{ width: 160, height: 160 }} />
      {/* Written only once the band has stopped, and never where it lies. */}
      <Animated.View style={{ position: 'absolute', left: 40, top: 21, width: 80, opacity: v }}>
        <Text numberOfLines={1} style={{ fontFamily: fonts.serifBold, fontSize: 12, lineHeight: 14, color: colors.ink, marginBottom: 5 }}>{name}</Text>
        {first !== 0 && <Text style={{ fontFamily: fonts.sans, fontSize: 8, lineHeight: 11, color: colors.inkSoft }}>No notes yet</Text>}
      </Animated.View>
    </View>
  );
}

function NewFolderSheet({ visible, onClose }: { visible: boolean; onClose: () => void }) {
  const [name, setName] = useState('');
  const prefill = useStore((s) => s.newFolderName);
  // Where the band stops, and stays on the folder that is made.
  const [rest, setRest] = useState(() => Math.floor(Math.random() * 5));
  useEffect(() => { if (visible) { setName(prefill); setRest(Math.floor(Math.random() * 5)); } }, [visible, prefill]);
  const create = () => { if (!name.trim()) return; ease(); useStore.getState().addFolder(name, rest); void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success); onClose(); };
  const shown = name.trim() || 'Recipes';
  return (
    <Sheet visible={visible} onClose={onClose}>
      <Text style={[H1, { fontSize: 26, lineHeight: 32 }]}>New stack</Text>
      <Text style={[SUB, { marginTop: 6, lineHeight: 18 }]}>The name goes on the front page as you type.</Text>
      {/* The typed name is written on the front page of the stack as it is typed. */}
      <View importantForAccessibility="no-hide-descendants" style={{ alignItems: 'center', marginTop: 2, marginBottom: 4 }}>
        {visible && <FolderSlide rest={rest} name={shown} />}
      </View>
      <Text style={[SUB, { marginLeft: 4, marginBottom: 6 }]}>Name</Text>
      <TextInput value={name} onChangeText={setName} placeholder="Recipes" placeholderTextColor="#9A958B" autoFocus={!prefill} returnKeyType="done" onSubmitEditing={create} style={{ height: 50, borderRadius: 16, paddingHorizontal: 16, fontFamily: fonts.sans, fontSize: 17, color: colors.text, backgroundColor: colors.card, borderWidth: 1.5, borderColor: colors.ink }} />
      <View style={{ flexDirection: 'row', alignItems: 'center', gap: 8, marginTop: 12, marginLeft: 4 }}>
        <Icon name="mic" size={16} width={1.8} color={colors.inkSoft} />
        <Text style={[SUB, { flex: 1, lineHeight: 18 }]}>Or tap the mic and say “{name.trim() || 'new stack'}”.</Text>
      </View>
      <View style={{ flexDirection: 'row', gap: 10, marginTop: 18 }}>
        <View style={{ flex: 1 }}><Press onPress={onClose} scale={0.97} style={{ height: 52, borderRadius: 26, alignItems: 'center', justifyContent: 'center', borderWidth: 1, borderColor: 'rgba(25,56,130,0.22)' }}><Text style={{ fontFamily: fonts.sansBold, fontSize: 16, color: colors.ink }}>Cancel</Text></Press></View>
        <View style={{ flex: 1 }}><Press onPress={create} scale={0.97} disabled={!name.trim()} style={{ height: 52, borderRadius: 26, alignItems: 'center', justifyContent: 'center', backgroundColor: colors.ink }}><Text style={{ fontFamily: fonts.sansBold, fontSize: 16, color: colors.paper }}>Create</Text></Press></View>
      </View>
    </Sheet>
  );
}

/** Rename one folder: the new name is written on the stack as it is typed. */
function RenameSheet({ name, onClose }: { name: string | null; onClose: () => void }) {
  const [text, setText] = useState('');
  useEffect(() => { if (name) setText(name); }, [name]);
  const st = useStore.getState();
  const save = () => { if (name && st.renameFolder(name, text)) void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success); onClose(); };
  return (
    <Sheet visible={!!name} onClose={onClose}>
      <Text style={[H1, { fontSize: 26, lineHeight: 32 }]}>Rename stack</Text>
      <View style={{ alignItems: 'center', marginTop: 2, marginBottom: 4 }}>
        <Stack title={text.trim() || name || ''} lines={[]} band={name ? st.bandOf(name) : 96} size={160} />
      </View>
      <Text style={[SUB, { marginLeft: 4, marginBottom: 6 }]}>Name</Text>
      <TextInput value={text} onChangeText={setText} autoFocus selectTextOnFocus returnKeyType="done" onSubmitEditing={save} style={{ height: 50, borderRadius: 16, paddingHorizontal: 16, fontFamily: fonts.sans, fontSize: 17, color: colors.text, backgroundColor: colors.card, borderWidth: 1.5, borderColor: colors.ink }} />
      <View style={{ flexDirection: 'row', gap: 10, marginTop: 18 }}>
        <View style={{ flex: 1 }}><Press onPress={onClose} scale={0.97} style={{ height: 52, borderRadius: 26, alignItems: 'center', justifyContent: 'center', borderWidth: 1, borderColor: 'rgba(25,56,130,0.22)' }}><Text style={{ fontFamily: fonts.sansBold, fontSize: 16, color: colors.ink }}>Cancel</Text></Press></View>
        <View style={{ flex: 1 }}><Press onPress={save} scale={0.97} disabled={!text.trim()} style={{ height: 52, borderRadius: 26, alignItems: 'center', justifyContent: 'center', backgroundColor: colors.ink }}><Text style={{ fontFamily: fonts.sansBold, fontSize: 16, color: colors.paper }}>Rename</Text></Press></View>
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
        <Text style={{ fontFamily: fonts.sansBold, fontSize: 15, color: colors.text }}>{title}</Text>
        <Text style={{ fontFamily: fonts.sans, fontSize: 12.5, color: colors.inkSoft, marginTop: 1 }}>{line}</Text>
      </View>
      <View style={{ width: 22, height: 22, borderRadius: 11, borderWidth: 1.5, borderColor: colors.ink, alignItems: 'center', justifyContent: 'center', backgroundColor: mode === m ? colors.ink : 'transparent' }}>
        {mode === m && <Icon name="check" size={13} width={2.8} color={colors.paper} />}
      </View>
    </Pressable>
  );
  const exportAll = () => void Share.share({ title: 'Xchilp notes', message: notes.map((n) => `# ${plainText(n)}`).join('\n\n') || 'No notes yet' });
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
      <SectionHeading icon="stack" text="Your notes" />
      <View style={[frost, { borderRadius: 18, overflow: 'hidden' }]}>
        <Pressable onPress={exportAll} android_ripple={{ color: 'rgba(25,56,130,0.08)' }} style={{ minHeight: 50, paddingHorizontal: 16, justifyContent: 'center', borderBottomWidth: 1, borderColor: 'rgba(25,56,130,0.08)' }}><Text style={{ fontFamily: fonts.sans, fontSize: 15, color: colors.text }}>Export all notes</Text></Pressable>
        <Pressable onPress={() => Alert.alert('Delete every note?', 'This removes all notes from this phone and cannot be undone.', [{ text: 'Cancel', style: 'cancel' }, { text: 'Delete all', style: 'destructive', onPress: () => { st.deleteAll(); onClose(); } }])} android_ripple={{ color: 'rgba(217,72,43,0.1)' }} style={{ minHeight: 50, paddingHorizontal: 16, justifyContent: 'center' }}><Text style={{ fontFamily: fonts.sans, fontSize: 15, color: colors.live }}>Delete all notes</Text></Pressable>
      </View>
    </Sheet>
  );
}
