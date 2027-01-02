import React, { useContext, useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react';
import { Alert, Animated, Dimensions, Keyboard, LayoutAnimation, Modal, Platform, Pressable, ScrollView, Share, Text, TextInput, UIManager, View } from 'react-native';
import * as Haptics from 'expo-haptics';
import { colors, fonts } from './theme';
import { useStore, doneCount, shortWhen, isWritten, linesOf, poemLines, wordCount, plainText, type Note, type Spot } from '../store';
import { SmallStack, Stack, StackSprite } from './stack';
import { NotePages, PinnedRows } from './pages';
import { BottomBar, EditChip, NoteGrid, SelectAllChip, ViewButton } from './cards';
import { ComposeHost, MicKey } from './compose';
import { NoteHeard } from './talk';
import { ReplyPill } from './reply';
import { SettingsSide } from './settings';
import { JustSay, Title, Written } from './written';
import { NewShelfSheet, ShelfGrid, ShelvingSheet } from './shelves';
import { Slide } from './bloom';
import { useVoice } from '../engine/voice';
import { BackChip, BottomFade, calm, ChipIcon, frost, Icon, PageWays, Press, spotOf, Rise, SectionHeading, SeeAll, SoftTop, TOP, BOTTOM, useKeyboard, TopBar } from './parts';
import { SECTION_ORDER, sectionFor } from '../core/sections';
import { readLog } from '../log';
import type { Item } from '../core/types';

if (Platform.OS === 'android' && UIManager.setLayoutAnimationEnabledExperimental) UIManager.setLayoutAnimationEnabledExperimental(true);
const ease = () => LayoutAnimation.configureNext(LayoutAnimation.create(280, 'easeInEaseOut', 'opacity'));

const H1 = { fontFamily: fonts.serifBold, fontSize: 28, lineHeight: 34, color: colors.text } as const;
const lower = (s: string) => (/^(Today|Yesterday)$/.test(s) ? s.toLowerCase() : s);
/** The newest note's own lines, for the front page of a folder's stack. */
const frontPage = (n?: Note) => ({ title: n?.title ?? '', lines: n ? linesOf(n).slice(0, 8) : [] });
const SUB = { fontFamily: fonts.sans, fontSize: 13, color: colors.inkSoft } as const;

// ---------- Home

export function Home() {
  const notes = useStore((s) => s.notes);
  const push = useStore((s) => s.push);
  const folderList = useStore((s) => s.folderList);
  const folderNames = useStore((s) => s.folders);
  const newFolder = useStore((s) => s.newFolderOpen);
  const shelves = useStore((s) => s.shelves);
  const setNewFolder = (v: boolean) => useStore.getState().set({ newFolderOpen: v });

  const newest = useMemo(() => [...notes].sort((a, b) => b.updatedAt - a.updatedAt), [notes]);
  const pinned = newest.filter((n) => n.pinned).slice(0, 3);
  const recent = newest.filter((n) => !n.pinned).slice(0, 6);
  const allFolders = useMemo(() => folderList(), [notes, folderNames]);
  return (
    <View style={{ flex: 1 }}>
    <SettingsSide>
    <ComposeHost>
      <SoftTop>
      <ScrollView showsVerticalScrollIndicator={false} contentContainerStyle={{ paddingTop: TOP + 40, paddingBottom: 170 + BOTTOM }}>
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
          <View style={{ marginTop: 8, paddingHorizontal: 16 }}><SmallFolders folders={allFolders.slice(0, 5)} newest={newest} /></View>
        </Rise>
        <Rise order={3} style={{ marginTop: 14 }}>
          <View style={{ paddingLeft: 20, paddingRight: 14 }}><SectionHeading icon="shelf" text={shelves.length ? `Cases (${shelves.length})` : 'Cases'} right={shelves.length ? <SeeAll onPress={() => push({ name: 'shelves' })} /> : undefined} /></View>
          {shelves.length ? <View style={{ marginTop: 10, paddingHorizontal: 16 }}><ShelfGrid shelves={shelves.slice(0, 6)} /></View> : (
            // Nothing yet: one quiet line, which makes the first one.
            <Press onPress={() => useStore.getState().set({ newShelfOpen: true })} label="New case" scale={0.985} style={{ flexDirection: 'row', alignItems: 'center', gap: 10, height: 44, marginHorizontal: 20 }}>
              <Text style={{ flex: 1, fontFamily: fonts.sansMed, fontSize: 16, color: colors.text }}>Make a shelf</Text>
              <Text style={{ fontFamily: fonts.sans, fontSize: 13, color: colors.inkSoft }}>Keeps stacks together</Text>
            </Press>
          )}
        </Rise>
      </ScrollView>
      </SoftTop>

      <BottomFade />
      <BottomBar onMove={askMove} />

      <TopBar
        left={<ChipIcon name="gear" label="Settings" onPress={() => useStore.getState().set({ settingsOpen: true })} />}
        right={<><EditChip /><ChipIcon name="stackPlus" label="New stack" onPress={() => setNewFolder(true)} /></>}
      />
    </ComposeHost>
    </SettingsSide>
      <NewFolderSheet visible={newFolder} onClose={() => setNewFolder(false)} />
      <MoveSheet />
      <NewShelfSheet />
    </View>
  );
}

/** Which stack the selected notes go to. The phone's own list, or ours when there are more than three. */
function askMove() { useStore.getState().set({ moving: true }); }

function MoveSheet() {
  const open = useStore((s) => s.moving);
  const st = useStore.getState();
  const close = () => st.set({ moving: false });
  return (
    <Sheet visible={open} onClose={close}>
      <Text style={[H1, { fontSize: 26, lineHeight: 32, marginBottom: 6 }]}>Move to</Text>
      <ScrollView style={{ maxHeight: 380 }} showsVerticalScrollIndicator={false}>
        {open && st.folderList().map((f) => (
          <Pressable key={f.name} accessibilityRole="button" accessibilityLabel={`Move to ${f.name}`} onPress={() => { void Haptics.selectionAsync(); close(); ease(); const id = st.currentNoteId(); if (id) st.moveNote(id, f.name); else st.moveSelected(f.name); }} style={({ pressed }) => ({ height: 52, flexDirection: 'row', alignItems: 'center', gap: 14, opacity: pressed ? 0.5 : 1 })}>
            <Icon name="stack" size={20} color={colors.text} width={1.8} />
            <Text style={{ flex: 1, fontFamily: fonts.sansMed, fontSize: 17, color: colors.text }}>{f.name}</Text>
            <Text style={SUB}>{f.count}</Text>
          </Pressable>
        ))}
      </ScrollView>
    </Sheet>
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
  const size1 = useStore((s) => s.prefs.size);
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
  // The title waits until the typing is done, so it never changes under someone's hands.
  const wrote = useRef(false);
  useEffect(() => { if (typing) wrote.current = true; else if (wrote.current) { wrote.current = false; useStore.getState().nameSoon(id); } }, [typing]);
  if (!note) return null;
  const startTyping = () => { if (typing || listening) return; void Haptics.selectionAsync(); ease(); setTyping(true); setTimeout(() => field.current?.focus(), 60); };
  const stopTyping = () => { up.current = false; Keyboard.dismiss(); setDraft(''); ease(); setTyping(false); };
  const enter = () => { const t = draft; setDraft(''); if (t.trim()) { useStore.getState().typed(id, t); void Haptics.selectionAsync(); } };

  const written = isWritten(note);
  const items = written ? [] : note.list.items;
  const sorted = note.list.grouped;
  const lines = note.kind === 'poem' ? poemLines(note) : [];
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
      <SoftTop>
      <ScrollView ref={scroll} keyboardShouldPersistTaps="handled" showsVerticalScrollIndicator={false} contentContainerStyle={{ flexGrow: 1 }}>
        {/* The empty page under the words: tap it to type. */}
        <Pressable onPress={startTyping} accessibilityLabel="Type here" accessible={false} style={{ flexGrow: 1, paddingTop: TOP + 54, paddingHorizontal: 24, paddingBottom: (kb > 0 ? kb + 80 : listening ? 270 : 140) + BOTTOM }}>
        <Title id={id} title={note.title} />
        <View style={{ flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', marginTop: 2, marginBottom: 12, minHeight: written ? 18 : 30 }}>
          <Text style={SUB}>{note.kind === 'poem' ? (lineCount ? `${when} · ${lineCount} line${lineCount === 1 ? '' : 's'}` : `${when} · empty`) : note.kind === 'text' ? (words ? `${when} · ${words} word${words === 1 ? '' : 's'}` : `${when} · empty`) : items.length ? `${when} · ${items.length} item${items.length === 1 ? '' : 's'}, ${doneCount(note)} done` : `${when} · empty`}</Text>
          {items.length > 0 && (
            <Press onPress={sort} label={sorted ? 'Sorted' : 'Sort'} style={{ height: 30, borderRadius: 15, paddingHorizontal: 12, flexDirection: 'row', alignItems: 'center', gap: 5, backgroundColor: sorted ? colors.ink : 'rgba(255,255,255,0.6)', borderWidth: 1, borderColor: sorted ? colors.ink : 'rgba(25,56,130,0.18)' }}>
              <Icon name={sorted ? 'check' : 'sort'} size={12} width={2.4} color={sorted ? colors.paper : colors.ink} />
              <Text style={{ fontFamily: fonts.sansBold, fontSize: 13, color: sorted ? colors.paper : colors.ink }}>{sorting ? 'Sorting' : sorted ? 'Sorted' : 'Sort'}</Text>
            </Press>
          )}
        </View>

        {/* Plain text: paragraphs in Newsreader. A poem: its own lines, in italic. A blank line between parts. */}
        {note.kind === 'text' && <Written id={id} body={note.body ?? ''} scale={size1} />}
        {lines.map((l, i) => l ? <Text key={i} style={{ fontFamily: fonts.serifItalic, fontSize: 19 * size1, lineHeight: 28 * size1, color: colors.text }}>{l}</Text> : <View key={i} style={{ height: 26 * size1 }} />)}

        {items.length === 0 && !words && !listening && !typing && (
          <View style={{ marginTop: 12, gap: 4 }}>
            <Text style={{ fontFamily: fonts.serif, fontSize: 22, color: colors.text }}>Tap the mic and say it.</Text>
            <Text style={{ fontFamily: fonts.sans, fontSize: 15, color: colors.inkSoft }}>Or tap here to type.</Text>
          </View>
        )}

        {groups.map((g) => (
          <View key={g.title || 'all'}>
            {!!g.title && <Text style={[SUB, { marginTop: 14, marginBottom: 2 }]}>{g.title}</Text>}
            {g.items.map((it, i) => (
              <Rise key={it.id} still={!fresh} order={Math.min(i, 3) + 1} far={18}>
              <Pressable accessibilityRole="checkbox" accessibilityState={{ checked: it.checked }} onPress={() => { if (useStore.getState().prefs.tick) void Haptics.selectionAsync(); ease(); useStore.getState().toggleItem(id, it.id); }} style={{ flexDirection: 'row', alignItems: 'center', gap: 12, minHeight: 36 * size1 }}>
                <View style={{ width: 20 * size1, height: 20 * size1, borderRadius: 10 * size1, borderWidth: 1.4, borderColor: colors.ink, backgroundColor: it.checked ? colors.ink : 'transparent', alignItems: 'center', justifyContent: 'center' }}>
                  {it.checked && <Icon name="check" size={12 * size1} width={3} color={colors.paper} />}
                </View>
                <Text style={{ flex: 1, fontFamily: fonts.serif, fontSize: 19 * size1, lineHeight: 26 * size1, color: it.checked ? colors.inkSoft : colors.text, textDecorationLine: it.checked ? 'line-through' : 'none' }}>{it.name}</Text>
                {!!it.qty && <Text style={SUB}>{it.qty}</Text>}
              </Pressable>
              </Rise>
            ))}
          </View>
        ))}
        </Pressable>
      </ScrollView>
      </SoftTop>

      <BottomFade solid={kb > 0 ? kb + 50 : undefined} />
      <NoteHeard on={listening} />
      {typing ? (
        // While typing: the field and its arrow, right above the keyboard.
        <View style={{ position: 'absolute', left: 16, right: 16, bottom: kb > 0 ? kb + 10 : BOTTOM, flexDirection: 'row', alignItems: 'center', gap: 10 }}>
          <TextInput ref={field} value={draft} onChangeText={setDraft} onSubmitEditing={enter} submitBehavior="submit" returnKeyType="next" placeholder={written ? 'Type, then return' : 'Type an item, then return'} placeholderTextColor="#8B867C" accessibilityLabel="Type an item" style={{ flex: 1, height: 46, borderRadius: 23, paddingHorizontal: 16, paddingVertical: 0, fontFamily: fonts.sans, fontSize: 16, color: colors.text, backgroundColor: colors.card, borderWidth: 1.5, borderColor: colors.ink }} />
          <Press onPress={draft ? enter : stopTyping} label={draft ? 'Add this line' : 'Hide the keyboard'} scale={0.9} style={{ width: 46, height: 46, borderRadius: 23, alignItems: 'center', justifyContent: 'center', backgroundColor: colors.ink }}>
            <Icon name={draft ? 'up' : 'keyboard'} size={20} width={draft ? 2.4 : 1.9} color={colors.paper} />
          </Press>
        </View>
      ) : (
        // The small round mic, and beside it what just changed, with Undo.
        <View pointerEvents="box-none" style={{ position: 'absolute', left: 16, right: 16, bottom: BOTTOM, flexDirection: 'row', alignItems: 'center', gap: 16 }}>
          <View pointerEvents="box-none" style={{ flex: 1 }}><ReplyPill noteId={id} inset={false} /></View>
          <MicKey
            face={listening ? 'stop' : 'mic'}
            label={listening ? 'Stop' : phase !== 'idle' ? 'One moment' : 'Keep talking'}
            disabled={phase === 'transcribing' || phase === 'thinking'}
            tap={toggle}
            hold={() => { if (!listening) toggle(); }}
            letGo={release}
          />
        </View>
      )}

      <TopBar left={<BackChip onPress={pop} />} right={<ChipIcon name="more" label="Note menu" onPress={() => setMenu(true)} />} />
      <NoteMenu note={note} visible={menu} onClose={() => setMenu(false)} />
      <MoveSheet />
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
  const [saying, setSaying] = useState(false);
  const st = useStore.getState();
  const text = plainText(note);
  const row = (label: string, onPress: () => void, danger?: boolean) => (
    <Pressable onPress={() => { onClose(); onPress(); }} android_ripple={{ color: 'rgba(25,56,130,0.08)' }} style={{ minHeight: 50, paddingHorizontal: 18, justifyContent: 'center', borderBottomWidth: 1, borderColor: 'rgba(25,56,130,0.08)' }}>
      <Text style={{ fontFamily: fonts.sans, fontSize: 16, color: danger ? colors.live : colors.ink }}>{label}</Text>
    </Pressable>
  );
  return (
    <>
    <Sheet visible={saying} onClose={() => setSaying(false)}><JustSay /></Sheet>
    <Sheet visible={visible} onClose={onClose}>
      <View style={[frost, { borderRadius: 18, overflow: 'hidden' }]}>
        {row(note.pinned ? 'Unpin note' : 'Pin note', () => { if (!st.togglePin(note.id)) Alert.alert('Three notes are pinned already'); })}
        {row('Move to stack', () => st.set({ moving: true }))}
        {row('What you can say', () => setTimeout(() => setSaying(true), 60))}
        {row('Share', () => { void Share.share({ message: text, title: note.title }); })}
        {row('Session log', async () => { const log = await readLog(); log ? void Share.share({ message: log, title: 'Xchilp session log' }) : Alert.alert('No sessions logged yet'); })}
        {row('Delete note', () => Alert.alert('Delete this note?', 'This cannot be undone.', [{ text: 'Cancel', style: 'cancel' }, { text: 'Delete', style: 'destructive', onPress: () => st.deleteNote(note.id) }]), true)}
      </View>
    </Sheet>
    </>
  );
}

// ---------- Folder, Recent, Search

/** Large Newsreader title in cool black with a grey line under it. */
export function PageTitle({ title, sub, size = 34 }: { title: string; sub: string; size?: number }) {
  const big = size > 30;
  return (
    <View style={{ paddingHorizontal: 4, paddingBottom: big ? 20 : 14 }}>
      <Text numberOfLines={1} style={[H1, { fontSize: size, lineHeight: size + 6 }]}>{title}</Text>
      <Text style={{ fontFamily: fonts.sans, fontSize: big ? 15 : 13, lineHeight: big ? 20 : 18, color: colors.inkSoft, marginTop: 2 }}>{sub}</Text>
    </View>
  );
}

/** The stack on its way from where it was tapped to the top of its page. It goes up in a slight curve, and back the same way. */
export function Flight({ name, from, v }: { name: string; from: Spot; v: Animated.Value }) {
  const notes = useStore((s) => s.notes);
  const n = useMemo(() => notes.filter((x) => x.folder === name).sort((a, b) => b.updatedAt - a.updatedAt), [notes, name]);
  const front = frontPage(n[0]);
  useLayoutEffect(() => { useStore.getState().set({ flying: name }); return () => { if (useStore.getState().flying === name) useStore.getState().set({ flying: '' }); }; }, []);
  const x = 20 - 8.5, y = TOP + 46 - 5, steps = [0, 0.25, 0.5, 0.75, 1];
  return (
    <Animated.View pointerEvents="none" importantForAccessibility="no-hide-descendants" style={{ position: 'absolute', left: 0, top: 0, width: 148, height: 148, transformOrigin: [0, 0, 0], transform: [
      { translateX: v.interpolate({ inputRange: [0, 1], outputRange: [from.x, x] }) },
      { translateY: v.interpolate({ inputRange: steps, outputRange: steps.map((k) => from.y * (1 - k) + y * k - 26 * k * (1 - k)) }) },
      { scale: v.interpolate({ inputRange: [0, 1], outputRange: [1, 0.48] }) },
    ] }}>
      <SmallStack title={front.title} lines={front.lines} count={n.length} band={useStore.getState().bandOf(name)} />
    </Animated.View>
  );
}

/** One folder: the stack opening beside its name, then its notes as boxes or as a list. */
export function FolderScreen({ name, flown }: { name: string; /** The stack flies in from where it was tapped and lands here. */ flown?: boolean }) {
  const { arrived } = useContext(PageWays);
  const notes = useStore((s) => s.notes);
  const pop = useStore((s) => s.pop);
  const view = useStore((s) => s.folderView);
  const editing = useStore((s) => s.editing);
  const inside = useMemo(() => notes.filter((n) => n.folder === name).sort((a, b) => b.updatedAt - a.updatedAt), [notes, name]);
  return (
    <View style={{ flex: 1 }}>
    <ComposeHost>
      <SoftTop>
      <ScrollView showsVerticalScrollIndicator={false} contentContainerStyle={{ paddingTop: TOP + 46, paddingHorizontal: 16, paddingBottom: 170 + BOTTOM }}>
        <View style={{ flexDirection: 'row', alignItems: 'center', gap: 10, paddingHorizontal: 4, paddingBottom: 16 }}>
          {/* Its place is kept until the picture has landed; then it opens. */}
          {arrived || !flown ? <StackSprite /> : <View style={{ width: 54, height: 64 }} />}
          <View style={{ width: 1, height: 30, backgroundColor: colors.rule }} />
          <View style={{ flex: 1 }}>
            <Text numberOfLines={1} style={[H1, { fontSize: 30, lineHeight: 34 }]}>{name}</Text>
            <Text style={[SUB, { marginTop: 2 }]}>{inside.length ? `${inside.length} note${inside.length === 1 ? '' : 's'} · last changed ${lower(shortWhen(inside[0].updatedAt))}` : 'No notes yet'}</Text>
          </View>
        </View>
        {inside.length ? <NoteGrid notes={inside} view={view} /> : <Text style={{ fontFamily: fonts.sans, fontSize: 14, color: colors.inkSoft, textAlign: 'center', marginTop: 16 }}>Say “new list” to add one here.</Text>}
      </ScrollView>
      </SoftTop>
      <BottomFade />
      <BottomBar onMove={askMove} />
      <TopBar left={editing ? <SelectAllChip ids={inside.map((n) => n.id)} /> : <BackChip onPress={pop} />} right={<><EditChip /><ViewButton view={view} onChange={(v) => { ease(); useStore.getState().set({ folderView: v }); }} /></>} />
    </ComposeHost>
    <MoveSheet />
    </View>
  );
}

/** Every note, newest first, as boxes two to a row or as a list. */
export function RecentScreen() {
  const notes = useStore((s) => s.notes);
  const pop = useStore((s) => s.pop);
  const view = useStore((s) => s.recentView);
  const editing = useStore((s) => s.editing);
  const all = useMemo(() => [...notes].sort((a, b) => b.updatedAt - a.updatedAt), [notes]);
  return (
    <View style={{ flex: 1 }}>
    <ComposeHost>
      <SoftTop>
      <ScrollView showsVerticalScrollIndicator={false} contentContainerStyle={{ paddingTop: TOP + 48, paddingHorizontal: 16, paddingBottom: 170 + BOTTOM }}>
        <PageTitle title="Recent notes" sub={editing ? 'Tap notes to select them' : `${notes.length} note${notes.length === 1 ? '' : 's'}, newest first`} size={30} />
        <NoteGrid notes={all} view={view} />
      </ScrollView>
      </SoftTop>
      <BottomFade />
      <BottomBar onMove={askMove} />
      <TopBar left={editing ? <SelectAllChip ids={all.map((n) => n.id)} /> : <BackChip onPress={pop} />} right={<><EditChip /><ViewButton view={view} onChange={(v) => { ease(); useStore.getState().set({ recentView: v }); }} /></>} />
    </ComposeHost>
    <MoveSheet />
    </View>
  );
}

/** Stacks three to a row, on Home, on All stacks and while editing. The first column's band starts on the page's left margin,
 *  the third one's ends on the right margin, and the middle one is centred. In edit mode a tap selects. */
export function SmallFolders({ folders, newest, editing }: { folders: { name: string; count: number; latest: number }[]; newest: Note[]; editing?: boolean }) {
  const push = useStore((s) => s.push);
  const selected = useStore((s) => s.selected);
  const flying = useStore((s) => s.flying);
  const spots = useRef<Record<string, React.ComponentRef<typeof View> | null>>({}).current;
  const st = useStore.getState();
  const W = Dimensions.get('window').width - 32;
  const x = [-22, (W - 148) / 2, W - 126];
  // The drawing, the name and, on Home, the day it last changed, then the gap to the next row.
  const row = editing ? 163 + 20 : 180 + 18;
  return (
    <View style={{ height: Math.ceil(folders.length / 3) * row }}>
      {folders.map((f, i) => {
        const front = frontPage(newest.find((n) => n.folder === f.name));
        const on = !!editing && selected.includes(f.name);
        return (
          <View key={f.name} pointerEvents="box-none" style={{ position: 'absolute', left: x[i % 3], top: Math.floor(i / 3) * row, width: 148 }}>
            {/* Selected, the stack keeps its own look and stands on a white card with a thin blue edge. */}
            {on && <View style={{ position: 'absolute', left: 12, right: 12, top: -7, bottom: -8, borderRadius: 16, borderWidth: 1.5, borderColor: colors.ink, backgroundColor: colors.card }} />}
            <Press scale={0.95} label={`${f.name}, ${f.count} notes${on ? ', selected' : ''}`} onPress={() => { void Haptics.selectionAsync(); if (editing) st.toggleSelected(f.name); else spotOf(spots[f.name], (from) => push({ name: 'folder', folder: f.name, from })); }} style={{ width: 148, alignItems: 'center' }}>
              <View ref={(v) => { spots[f.name] = v; }} collapsable={false} style={{ opacity: flying === f.name ? 0 : 1 }}><SmallStack title={front.title} lines={front.lines} count={f.count} band={st.bandOf(f.name)} selected={on} /></View>
              <Text numberOfLines={1} style={{ fontFamily: fonts.sansBold, fontSize: 15, lineHeight: 18, color: colors.text, marginTop: 3, maxWidth: 116 }}>{f.name}</Text>
              {!editing && <Text style={{ fontFamily: fonts.sans, fontSize: 13, lineHeight: 16, color: colors.inkSoft, marginTop: 1 }}>{f.latest ? shortWhen(f.latest) : 'Empty'}</Text>}
            </Press>
          </View>
        );
      })}
    </View>
  );
}

/** Every stack, three to a row, with its name and the day it last changed. */
export function FoldersScreen() {
  const notes = useStore((s) => s.notes);
  const folderNames = useStore((s) => s.folders);
  const pop = useStore((s) => s.pop);
  const st = useStore.getState();
  const editing = useStore((s) => s.editing);
  const made = useStore((s) => s.made);
  const [renaming, setRenaming] = useState<string | null>(null);
  const folders = useMemo(() => st.folderList(), [notes, folderNames, made]);
  const newest = useMemo(() => [...notes].sort((a, b) => b.updatedAt - a.updatedAt), [notes]);
  return (
    <View style={{ flex: 1 }}>
    <ComposeHost>
      <SoftTop>
      <ScrollView showsVerticalScrollIndicator={false} contentContainerStyle={{ paddingTop: TOP + 58, paddingHorizontal: 16, paddingBottom: 170 + BOTTOM }}>
        <PageTitle title="Stacks" sub={editing ? 'Tap stacks to select them' : `${folders.length} stack${folders.length === 1 ? '' : 's'}`} />
        <SmallFolders folders={folders} newest={newest} editing={editing} />
      </ScrollView>
      </SoftTop>
      <BottomFade />
      <BottomBar folders onRename={setRenaming} />
      <TopBar
        left={editing ? <SelectAllChip ids={folders.map((f) => f.name)} /> : <BackChip onPress={pop} />}
        right={<><EditChip />{!editing && <ChipIcon name="stackPlus" label="New stack" onPress={() => st.set({ newFolderOpen: true })} />}</>}
      />
    </ComposeHost>
      <NewFolderSheetHost />
      <ShelvingSheet />
      <NewShelfSheet />
      <RenameSheet name={renaming} onClose={() => setRenaming(null)} />
    </View>
  );
}

function NewFolderSheetHost() {
  const open = useStore((s) => s.newFolderOpen);
  return <NewFolderSheet visible={open} onClose={() => useStore.getState().set({ newFolderOpen: false })} />;
}

// ---------- sheets

/** Rises from the bottom: side gaps, rounded top corners, square bottom corners, no gap below. */
export function Sheet({ visible, onClose, children }: { visible: boolean; onClose: () => void; children: React.ReactNode }) {
  const kb = useKeyboard();
  const v = useRef(new Animated.Value(0)).current;
  useEffect(() => { if (visible) { v.setValue(0); Animated.spring(v, { toValue: 1, tension: 160, friction: 20, useNativeDriver: true }).start(); } }, [visible]);
  return (
    <Modal visible={visible} transparent statusBarTranslucent animationType="none" onRequestClose={onClose}>
      <Animated.View style={{ flex: 1, backgroundColor: 'rgba(0,0,0,0.4)', opacity: v }}>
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
