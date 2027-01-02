import React, { useContext, useEffect, useMemo, useRef, useState } from 'react';
import { Alert, Animated, Easing, Keyboard, PanResponder, Pressable, ScrollView, Share, StyleSheet, Text, TextInput, View, useWindowDimensions } from 'react-native';
import { LinearGradient } from 'expo-linear-gradient';
import * as Haptics from 'expo-haptics';
import * as Sharing from 'expo-sharing';
import * as FS from 'expo-file-system/legacy';
import { Buffer } from 'buffer';
import { colors, fonts } from './theme';
import { useStore, plainText, type Mode, type Prefs } from '../store';
import { Soft } from './bloom';
import { OnTop } from './compose';
import { startDeviceSetup, totalMb } from '../engine/setup';
import { fileNames, zip } from '../core/zip';
import { readLog } from '../log';
import { BOTTOM, calm, ChipIcon, Icon, SoftTop, TOP } from './parts';

const GLIDE = Easing.bezier(0.3, 0.75, 0.2, 1);
const PAGE = Easing.bezier(0.22, 0.9, 0.24, 1);
const gb = (mb: number) => (mb >= 1000 ? `${(mb / 1000).toFixed(1)} GB` : `${Math.round(mb)} MB`);
const pick = () => void Haptics.selectionAsync();

/** What the Back button does while Settings is open: from a page to the list, from the list to Home. Set by the open Settings. */
export const settingsBack: { current: (() => void) | null } = { current: null };

/**
 * Settings comes in from the left over Home, with the paper sliding across and Home blurring ahead of it. Drag right
 * anywhere on Home, or tap the gear. The left edge itself belongs to Android's own Back, so the drag can start further in.
 */
export function SettingsSide({ children }: { children: React.ReactNode }) {
  const W = useWindowDimensions().width;
  const open = useStore((s) => s.settingsOpen);
  const top = useContext(OnTop);
  const p = useRef(new Animated.Value(0)).current;
  /** Drawn only while any of it can be seen. */
  const [here, setHere] = useState(false);
  const at = useRef(0);
  const glide = (to: number) => {
    at.current = to;
    Animated.timing(p, { toValue: to, duration: calm ? 160 : to ? 460 : 380, easing: GLIDE, useNativeDriver: true }).start(({ finished }) => { if (finished && to === 0) setHere(false); });
  };
  useEffect(() => {
    if (open) { setHere(true); glide(1); } else if (here) { Keyboard.dismiss(); glide(0); }
  }, [open]);

  const free = () => { const s = useStore.getState(); return s.compose === 'idle' && !s.editing && !s.newFolderOpen && !s.moving; };
  const make = (from: 0 | 1) => PanResponder.create({
    onMoveShouldSetPanResponder: (_, g) => Math.abs(g.dx) > 14 && Math.abs(g.dx) > Math.abs(g.dy) * 1.8 && (from ? g.dx < 0 : g.dx > 0 && free()),
    onPanResponderGrant: () => { at.current = from; if (!from) setHere(true); Keyboard.dismiss(); },
    onPanResponderMove: (_, g) => { at.current = Math.max(0, Math.min(1, from + g.dx / W)); p.setValue(at.current); },
    onPanResponderTerminationRequest: () => false,
    onPanResponderRelease: (_, g) => done(Math.abs(g.vx) > 0.3 ? g.vx > 0 : at.current > 0.5),
    onPanResponderTerminate: () => done(at.current > 0.5),
  });
  const done = (to: boolean) => { if (useStore.getState().settingsOpen === to) glide(to ? 1 : 0); else useStore.getState().set({ settingsOpen: to }); };
  const home = useMemo(() => make(0), [W]), side = useMemo(() => make(1), [W]);

  return (
    <View style={{ flex: 1, overflow: 'hidden' }}>
      <Animated.View {...(top && !open ? home.panHandlers : {})} importantForAccessibility={open ? 'no-hide-descendants' : 'auto'} style={{ flex: 1, transformOrigin: ['100%', '50%', 0], transform: [{ scale: p.interpolate({ inputRange: [0, 1], outputRange: [1, calm ? 1 : 0.975] }) }] }}>
        <Soft follow={here ? 'settings-side' : ''} style={{ flex: 1 }}>{children}</Soft>
      </Animated.View>
      {here && <View style={StyleSheet.absoluteFill} />}
      {here && (
        <Animated.View nativeID="settings-side" collapsable={false} {...side.panHandlers} accessibilityViewIsModal style={{ position: 'absolute', left: 0, top: 0, bottom: 0, width: W, transform: [{ translateX: p.interpolate({ inputRange: [0, 1], outputRange: [-W, 0] }) }] }}>
          {/* The paper's front edge is soft. */}
          <Animated.View pointerEvents="none" style={{ position: 'absolute', left: W - 1, top: 0, bottom: 0, width: W * 0.5, opacity: p.interpolate({ inputRange: [0, 0.4, 0.98, 1], outputRange: [0, 1, 1, 0] }) }}>
            <LinearGradient colors={[colors.paper, 'rgba(244,241,234,0.86)', 'rgba(244,241,234,0.5)', 'rgba(244,241,234,0)']} locations={[0, 0.24, 0.62, 1]} start={{ x: 0, y: 0 }} end={{ x: 1, y: 0 }} style={{ flex: 1 }} />
          </Animated.View>
          <View style={{ flex: 1, overflow: 'hidden', backgroundColor: colors.paper }}>
            {/* What is written moves only a little, and the paper uncovers it. */}
            <Animated.View style={{ flex: 1, opacity: p.interpolate({ inputRange: [0, 0.4, 1], outputRange: [0, 0, 1] }), transform: [{ translateX: p.interpolate({ inputRange: [0, 1], outputRange: [calm ? 0 : W - 84, 0] }) }] }}>
              <SettingsPage close={() => useStore.getState().set({ settingsOpen: false })} />
            </Animated.View>
          </View>
        </Animated.View>
      )}
    </View>
  );
}

// ---------- the list

type Key = 'examples' | 'speech' | 'language' | 'talk' | 'say' | 'place' | 'lists' | 'size' | 'haptics' | 'privacy' | 'export' | 'help' | 'delete';
type IconName = React.ComponentProps<typeof Icon>['name'];
const ROWS: { k: Key; icon: IconName; t: string; s: string }[] = [
  { k: 'examples', icon: 'stack', t: 'Example notes', s: 'sample dummy made up notes fill clear' },
  { k: 'speech', icon: 'mic', t: 'Speech', s: 'on this phone cloud download connection' },
  { k: 'language', icon: 'globe', t: 'Language', s: 'english' },
  { k: 'talk', icon: 'talk', t: 'Talk button', s: 'hold tap listen record' },
  { k: 'say', icon: 'say', t: 'What you can say', s: 'commands voice words' },
  { k: 'place', icon: 'stack', t: 'New notes go to', s: 'stack inbox' },
  { k: 'lists', icon: 'lists', t: 'Lists', s: 'sorted order as spoken' },
  { k: 'size', icon: 'size', t: 'Text size', s: 'small large bigger font' },
  { k: 'haptics', icon: 'buzz', t: 'Haptics', s: 'vibration taps feel' },
  { k: 'privacy', icon: 'shield', t: 'Privacy', s: 'saved voice sound cloud' },
  { k: 'export', icon: 'share', t: 'Export notes', s: 'text file zip share' },
  { k: 'help', icon: 'help', t: 'Help', s: 'problem log support' },
  { k: 'delete', icon: 'trash', t: 'Delete all notes', s: 'remove erase' },
];
const TALK: [Prefs['talk'], string, string][] = [
  ['both', 'Hold or tap', 'Hold and let go, or tap to start and stop.'],
  ['hold', 'Hold only', 'It listens only while your finger is down.'],
  ['tap', 'Tap only', 'Tap to start, tap again to stop.'],
];
/** The five sizes a note can be read at, as a share of the usual 19. */
const SIZES: [string, number][] = [['Small', 16.5 / 19], ['Default', 1], ['Large', 21.5 / 19], ['Larger', 24.5 / 19], ['Largest', 28 / 19]];
const SAYINGS: [string, string][] = [
  ['Start a list', '“Milk, eggs and bread”'], ['Tick something', '“Tick the milk”'], ['Take it back', '“Undo that”'], ['Remove something', '“Delete the eggs”'],
  ['New paragraph', '“New paragraph”'], ['Start a poem', '“New poem called rain”'], ['Open something', '“Open call notes”'], ['Find something', '“Search for the landlord”'],
  ['Move a note', '“Move this to Journal”'], ['Pin a note', '“Pin this”'], ['Make a stack', '“New stack recipes”'],
];
const sizeAt = (size: number) => SIZES.reduce((best, [, v], i) => (Math.abs(v - size) < Math.abs(SIZES[best][1] - size) ? i : best), 1);

function SettingsPage({ close }: { close: () => void }) {
  const W = useWindowDimensions().width;
  const mode = useStore((s) => s.mode);
  const prefs = useStore((s) => s.prefs);
  const [find, setFind] = useState('');
  const [page, setPage] = useState<Key | null>(null);
  /** Stays while the page slides away, so its words do not vanish first. */
  const [last, setLast] = useState<Key>('examples');
  const v = useRef(new Animated.Value(0)).current;
  const go = (k: Key | null) => {
    Keyboard.dismiss();
    if (k) setLast(k);
    setPage(k);
    Animated.timing(v, { toValue: k ? 1 : 0, duration: calm ? 140 : 380, easing: PAGE, useNativeDriver: true }).start();
  };
  useEffect(() => { settingsBack.current = () => (page ? go(null) : close()); return () => { settingsBack.current = null; }; }, [page]);

  const examples = useStore((s) => s.notes.some((n) => n.id.startsWith('ex-')));
  const value = (k: Key): string => k === 'examples' ? (examples ? 'On' : 'Off') : k === 'speech' ? (mode === 'device' ? 'On this phone' : 'In the cloud')
    : k === 'language' ? 'English'
    : k === 'talk' ? TALK.find((t) => t[0] === prefs.talk)![1]
    : k === 'place' ? (prefs.place || 'On their own')
    : k === 'lists' ? (prefs.sorted ? 'Sorted' : 'As spoken')
    : k === 'size' ? SIZES[sizeAt(prefs.size)][0]
    : k === 'haptics' ? (prefs.buzz || prefs.written || prefs.tick ? 'On' : 'Off') : '';
  const tap = (k: Key) => {
    if (k !== 'delete') { pick(); go(k); return; }
    void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Warning);
    Alert.alert('Delete every note?', 'This removes all notes from this phone. You can’t undo this.', [{ text: 'Cancel', style: 'cancel' }, { text: 'Delete all', style: 'destructive', onPress: () => { useStore.getState().deleteAll(); close(); } }]);
  };
  const q = find.trim().toLowerCase();
  const rows = ROWS.filter((r) => !q || r.t.toLowerCase().includes(q) || r.s.includes(q));

  return (
    <View style={{ flex: 1 }}>
      <Animated.View pointerEvents={page ? 'none' : 'auto'} importantForAccessibility={page ? 'no-hide-descendants' : 'auto'} style={[StyleSheet.absoluteFill, { opacity: v.interpolate({ inputRange: [0, 0.6], outputRange: [1, 0], extrapolate: 'clamp' }), transform: [{ translateX: v.interpolate({ inputRange: [0, 1], outputRange: [0, calm ? 0 : -W * 0.26] }) }] }]}>
        <SoftTop>
          {/* The end is the end: nothing stretches past the last line. */}
          <ScrollView overScrollMode="never" showsVerticalScrollIndicator={false} keyboardShouldPersistTaps="handled" keyboardDismissMode="on-drag" contentContainerStyle={{ paddingTop: TOP + 50, paddingHorizontal: 20, paddingBottom: BOTTOM + 12 }}>
            {rows.map((r) => (
              <Row key={r.k} label={value(r.k) ? `${r.t}, ${value(r.k)}` : r.t} onPress={() => tap(r.k)}>
                <Icon name={r.icon} size={24} width={1.8} color={r.k === 'delete' ? colors.live : colors.text} />
                <Text style={{ flex: 1, fontFamily: fonts.sansMed, fontSize: 17, lineHeight: 22, color: r.k === 'delete' ? colors.live : colors.text }}>{r.t}</Text>
                <Text numberOfLines={1} style={{ maxWidth: 150, fontFamily: fonts.sans, fontSize: 15, color: colors.inkSoft, marginRight: -8 }}>{value(r.k)}</Text>
                <Icon name="chevR" size={16} width={2.4} color="#A8A398" />
              </Row>
            ))}
            {!rows.length && <Text style={{ fontFamily: fonts.sans, fontSize: 15, color: colors.inkSoft, paddingTop: 18 }}>Nothing called that.</Text>}
            {!q && <Text style={{ fontFamily: fonts.sans, fontSize: 11, lineHeight: 14, color: '#8B867C', textAlign: 'center', paddingTop: 62 }}>© 2026 Xchilp</Text>}
          </ScrollView>
        </SoftTop>
        <View style={{ position: 'absolute', left: 62, right: 16, top: TOP, height: 36, borderRadius: 18, backgroundColor: '#E8E5DD', flexDirection: 'row', alignItems: 'center', gap: 8, paddingHorizontal: 14 }}>
          <Icon name="search" size={16} width={2.2} color="#8B867C" />
          <TextInput value={find} onChangeText={setFind} placeholder="Search settings" placeholderTextColor="#8B867C" accessibilityLabel="Search settings" autoCorrect={false} returnKeyType="done" style={{ flex: 1, height: 36, padding: 0, fontFamily: fonts.sans, fontSize: 16, color: colors.text, includeFontPadding: false }} />
          {!!find && <Pressable onPress={() => setFind('')} hitSlop={12} accessibilityRole="button" accessibilityLabel="Clear"><Icon name="x" size={15} width={2.4} color="#8B867C" /></Pressable>}
        </View>
      </Animated.View>

      <Animated.View pointerEvents={page ? 'auto' : 'none'} importantForAccessibility={page ? 'auto' : 'no-hide-descendants'} style={[StyleSheet.absoluteFill, { opacity: v.interpolate({ inputRange: [0.1, 0.7], outputRange: [0, 1], extrapolate: 'clamp' }), transform: [{ translateX: v.interpolate({ inputRange: [0, 1], outputRange: [calm ? 0 : W * 0.6, 0] }) }] }]}>
        <SoftTop>
          <ScrollView overScrollMode="never" showsVerticalScrollIndicator={false} contentContainerStyle={{ paddingTop: TOP + 64, paddingHorizontal: 24, paddingBottom: BOTTOM + 24 }}>
            <Inside k={last} />
          </ScrollView>
        </SoftTop>
        <View pointerEvents="none" style={{ position: 'absolute', left: 70, right: 70, top: TOP, height: 36, alignItems: 'center', justifyContent: 'center' }}>
          <Text accessibilityRole="header" style={{ fontFamily: fonts.sansBold, fontSize: 16, color: colors.text }}>{ROWS.find((r) => r.k === last)!.t}</Text>
        </View>
      </Animated.View>

      <View style={{ position: 'absolute', left: 16, top: TOP }}><ChipIcon name="chevL" label={page ? 'Back to settings' : 'Close settings'} onPress={() => (page ? go(null) : close())} /></View>
    </View>
  );
}

/** A row answers by fading under the finger. */
function Row({ children, onPress, label, tall, role = 'button', on }: { children: React.ReactNode; onPress: () => void; label: string; tall?: boolean; role?: 'button' | 'radio' | 'switch'; on?: boolean }) {
  return (
    <Pressable onPress={onPress} accessibilityRole={role} accessibilityLabel={label} accessibilityState={role === 'button' ? undefined : { checked: !!on }} style={({ pressed }) => [{ minHeight: tall ? 60 : 56, flexDirection: 'row', alignItems: 'center', gap: 16, opacity: pressed ? 0.5 : 1 }, tall && { paddingVertical: 10 }]}>
      {children}
    </Pressable>
  );
}

// ---------- the pages behind the rows

const name = { fontFamily: fonts.sansMed, fontSize: 17, lineHeight: 22, color: colors.text } as const;
const small = { fontFamily: fonts.sans, fontSize: 14, lineHeight: 19, color: colors.inkSoft, marginTop: 1 } as const;

function Inside({ k }: { k: Key }) {
  const notes = useStore((s) => s.notes);
  const folders = useStore((s) => s.folders);
  const prefs = useStore((s) => s.prefs);
  const mode = useStore((s) => s.mode);
  const dl = useStore((s) => s.download);
  const st = useStore.getState();
  const set = (p: Partial<Prefs>) => { pick(); st.setPref(p); };

  if (k === 'examples') {
    const on = notes.some((n) => n.id.startsWith('ex-'));
    return (
      <Row tall role="switch" on={on} label="Show example notes" onPress={() => { if (on) st.clearMonths(); else st.fillMonths(); void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success); }}>
        <View style={{ flex: 1 }}><Text style={name}>Show example notes</Text><Text style={small}>Seven months of made-up notes, so you can see the app full. Your own notes are never touched.</Text></View>
        <Switch on={on} />
      </Row>
    );
  }
  if (k === 'speech') {
    const phone = dl.state === 'ready' ? 'Downloaded. No connection needed.'
      : dl.state === 'downloading' ? `Downloading, ${Math.round(dl.pct * 100)}% of ${gb(totalMb())}. The cloud is used until then.`
      : dl.state === 'loading' ? 'Getting ready.'
      : dl.state === 'error' ? 'The download stopped. Tap to try again.'
      : `No connection needed. ${gb(totalMb())}, once.`;
    const choose = (m: Mode) => { pick(); if (m === 'cloud' || dl.state === 'ready') st.set({ mode: m }); else void startDeviceSetup(); };
    return <Choices rows={[['device', 'On this phone', phone], ['cloud', 'In the cloud', 'Starts right away. Needs a connection.']]} now={mode ?? 'cloud'} onPick={(m) => choose(m as Mode)} />;
  }
  if (k === 'language') return <><Choices rows={[['en', 'English', '']]} now="en" onPick={() => {}} /><Text style={[small, { fontSize: 15, lineHeight: 21, marginTop: 14 }]}>More languages come later.</Text></>;
  if (k === 'talk') return <Choices rows={TALK} now={prefs.talk} onPick={(t) => set({ talk: t as Prefs['talk'] })} />;
  if (k === 'lists') return <Choices rows={[['no', 'As spoken', 'Exactly the order you said them in.'], ['yes', 'Sorted for me', 'Grouped by kind. The rest goes under Others.']]} now={prefs.sorted ? 'yes' : 'no'} onPick={(t) => set({ sorted: t === 'yes' })} />;
  if (k === 'place') return <Choices rows={[['', 'On their own', 'In Recent notes, in no stack. You can move them later.'] as [string, string, string], ...folders.map((f) => { const n = notes.filter((x) => x.folder === f).length; return [f, f, '', `${n} note${n === 1 ? '' : 's'}`] as [string, string, string, string]; })]} now={prefs.place} onPick={(f) => set({ place: f })} />;
  if (k === 'size') return <Size size={prefs.size} onPick={(size) => set({ size })} />;
  if (k === 'haptics') return (
    <>
      {([['buzz', 'When recording starts', 'One firm tap, so you know it heard you.'], ['written', 'When something is written', 'A soft tap as the words land.'], ['tick', 'When you tick an item', 'A light click.']] as const).map(([key, t, d], i) => (
        <View key={key} style={{ borderBottomWidth: i < 2 ? 1 : 0, borderColor: colors.line }}>
          <Row tall role="switch" on={prefs[key]} label={t} onPress={() => { st.setPref({ [key]: !prefs[key] }); if (!prefs[key]) pick(); }}>
            <View style={{ flex: 1 }}><Text style={name}>{t}</Text><Text style={small}>{d}</Text></View>
            <Switch on={prefs[key]} />
          </Row>
        </View>
      ))}
    </>
  );
  if (k === 'say') return (
    <>
      {SAYINGS.map(([a, b], i) => (
        <View key={a} style={{ flexDirection: 'row', alignItems: 'baseline', gap: 14, paddingVertical: 12, borderBottomWidth: i < SAYINGS.length - 1 ? 1 : 0, borderColor: colors.line }}>
          <Text style={{ width: 132, fontFamily: fonts.sansMed, fontSize: 15, lineHeight: 21, color: colors.text }}>{a}</Text>
          <Text style={{ flex: 1, fontFamily: fonts.serif, fontSize: 17, lineHeight: 22, color: colors.inkSoft }}>{b}</Text>
        </View>
      ))}
    </>
  );
  if (k === 'privacy') return (
    <>
      <Fact icon="stack" t="Your notes" d="They are saved on this phone." />
      <Fact icon="mic" t="Your voice" d="The sound is never saved. Only the words are." />
      <Fact icon="cloud" t="The cloud" d="If you choose the cloud, what you say is sent there to be written down and understood. The note you are in and the names of your notes and stacks go with it, so that it knows what you mean. The words of a note are also sent when it needs a title." />
    </>
  );
  if (k === 'export') return (
    <>
      <Fact icon="list" t="One text file" d="Every note, one after another." onPress={() => void share(false)} />
      <Fact icon="stack" t="A file for each note" d="In a zip, sorted by stack." onPress={() => void share(true)} />
    </>
  );
  return <Help />;
}

function Help() {
  return (
    <>
      <Fact icon="help" t="Report a problem" d="Share the log: what you said, and what Xchilp did with it. You choose where it goes." onPress={async () => { const log = await readLog(); log ? void Share.share({ message: log, title: 'Xchilp session log' }) : Alert.alert('No sessions logged yet'); }} />
    </>
  );
}

/** Rows to choose one from, with a tick at the end of the one in use. */
function Choices({ rows, now, onPick }: { rows: (readonly [string, string, string, string?])[]; now: string; onPick: (k: string) => void }) {
  return (
    <>
      {rows.map(([key, t, d, n], i) => (
        <View key={key} style={{ borderBottomWidth: i < rows.length - 1 ? 1 : 0, borderColor: colors.line }}>
          <Row tall role="radio" on={now === key} label={t} onPress={() => onPick(key)}>
            <View style={{ flex: 1 }}><Text style={name}>{t}</Text>{!!d && <Text style={small}>{d}</Text>}</View>
            {!!n && <Text style={{ fontFamily: fonts.sans, fontSize: 15, color: colors.inkSoft }}>{n}</Text>}
            <Pop on={now === key} />
          </Row>
        </View>
      ))}
    </>
  );
}

/** The tick, which comes up with a small spring. */
function Pop({ on }: { on: boolean }) {
  const v = useRef(new Animated.Value(on ? 1 : 0)).current;
  useEffect(() => { Animated.spring(v, { toValue: on ? 1 : 0, tension: 240, friction: 12, useNativeDriver: true }).start(); }, [on]);
  return <Animated.View style={{ opacity: v.interpolate({ inputRange: [0, 1], outputRange: [0, 1], extrapolate: 'clamp' }), transform: [{ scale: v.interpolate({ inputRange: [0, 1], outputRange: [0.6, 1] }) }] }}><Icon name="check" size={20} width={2.4} /></Animated.View>;
}

function Switch({ on }: { on: boolean }) {
  const v = useRef(new Animated.Value(on ? 1 : 0)).current;
  useEffect(() => { Animated.spring(v, { toValue: on ? 1 : 0, tension: 220, friction: 15, useNativeDriver: true }).start(); }, [on]);
  return (
    <View style={{ width: 50, height: 30, borderRadius: 15, backgroundColor: '#D5D0C4', overflow: 'hidden' }}>
      <Animated.View style={[StyleSheet.absoluteFill, { backgroundColor: colors.ink, opacity: v.interpolate({ inputRange: [0, 1], outputRange: [0, 1], extrapolate: 'clamp' }) }]} />
      <Animated.View style={{ position: 'absolute', left: 2, top: 2, width: 26, height: 26, borderRadius: 13, backgroundColor: '#FFFFFF', transform: [{ translateX: v.interpolate({ inputRange: [0, 1], outputRange: [0, 20], extrapolate: 'clamp' }) }] }} />
    </View>
  );
}

function Fact({ icon, t, d, onPress }: { icon: IconName; t: string; d: string; onPress?: () => void }) {
  return (
    <Pressable onPress={onPress} disabled={!onPress} accessibilityRole={onPress ? 'button' : 'text'} accessibilityLabel={`${t}. ${d}`} style={({ pressed }) => ({ flexDirection: 'row', gap: 16, paddingVertical: 16, opacity: pressed ? 0.5 : 1 })}>
      <View style={{ marginTop: -1 }}><Icon name={icon} size={24} width={1.8} color={colors.text} /></View>
      <View style={{ flex: 1 }}>
        <Text style={name}>{t}</Text>
        <Text style={{ fontFamily: fonts.sans, fontSize: 15, lineHeight: 21, color: colors.inkSoft, marginTop: 3 }}>{d}</Text>
      </View>
    </Pressable>
  );
}

/** A piece of a real note, and under it five steps to slide between. The note changes as the finger passes each one. */
function Size({ size, onPick }: { size: number; onPick: (v: number) => void }) {
  const at = sizeAt(size);
  const [wide, setWide] = useState(0);
  const v = useRef(new Animated.Value(at)).current;
  const now = useRef(at); now.current = at;
  const run = useRef({ wide: 0, onPick }); run.current = { wide, onPick };
  const moving = useRef(false);
  /** Where the finger came down on the line. */
  const start = useRef(0);
  useEffect(() => { if (!moving.current) Animated.spring(v, { toValue: at, tension: 220, friction: 22, useNativeDriver: true }).start(); }, [at]);
  const pan = useRef(PanResponder.create({
    onStartShouldSetPanResponder: () => true,
    // The page behind must not take the finger for a swipe that closes Settings.
    onStartShouldSetPanResponderCapture: () => true,
    onPanResponderTerminationRequest: () => false,
    onPanResponderGrant: (e) => { moving.current = true; start.current = e.nativeEvent.locationX; slide(start.current); },
    onPanResponderMove: (_, g) => slide(start.current + g.dx),
    onPanResponderRelease: () => { moving.current = false; Animated.spring(v, { toValue: now.current, tension: 220, friction: 22, useNativeDriver: true }).start(); },
    onPanResponderTerminate: () => { moving.current = false; v.setValue(now.current); },
  })).current;
  const slide = (x: number) => {
    const w = run.current.wide; if (!w) return;
    const t = Math.max(0, Math.min(4, ((x - 22) / (w - 44)) * 4));
    v.setValue(t);
    const i = Math.round(t);
    if (i !== now.current) { now.current = i; run.current.onPick(SIZES[i][1]); }
  };
  const px = 19 * SIZES[at][1];
  return (
    <>
      <View style={{ height: 236, overflow: 'hidden', borderBottomWidth: 1, borderColor: colors.rule }}>
        <Text allowFontScaling={false} style={{ fontFamily: fonts.serifBold, fontSize: px * 1.36, lineHeight: px * 1.66, color: colors.text, marginBottom: px * 0.4 }}>Call notes</Text>
        <Text allowFontScaling={false} style={{ fontFamily: fonts.serif, fontSize: px, lineHeight: px * 1.37, color: colors.text }}>Supplier wants the deposit by Friday. Ask about the second batch, and whether delivery covers Ibadan or stops at the depot.</Text>
        <LinearGradient pointerEvents="none" colors={['rgba(244,241,234,0)', colors.paper]} style={{ position: 'absolute', left: 0, right: 0, bottom: 0, height: 40 }} />
      </View>
      <View style={{ flexDirection: 'row', alignItems: 'center', gap: 2, marginTop: 30 }}>
        <Text allowFontScaling={false} style={{ width: 14, textAlign: 'center', fontFamily: fonts.serif, fontSize: 17, color: colors.text }}>A</Text>
        <View {...pan.panHandlers} onLayout={(e) => setWide(e.nativeEvent.layout.width)} accessible accessibilityRole="adjustable" accessibilityLabel="Text size" accessibilityValue={{ text: SIZES[at][0] }} accessibilityActions={[{ name: 'increment' }, { name: 'decrement' }]} onAccessibilityAction={(e) => { const i = at + (e.nativeEvent.actionName === 'increment' ? 1 : -1); if (SIZES[i]) onPick(SIZES[i][1]); }} style={{ flex: 1, height: 44 }}>
          <View pointerEvents="none" style={{ position: 'absolute', left: 22, right: 22, top: 21, height: 2, borderRadius: 1, backgroundColor: colors.rule }} />
          {wide > 0 && <Animated.View pointerEvents="none" style={{ position: 'absolute', left: 22, width: wide - 44, top: 21, height: 2, borderRadius: 1, backgroundColor: colors.ink, transformOrigin: [0, 1, 0], transform: [{ scaleX: v.interpolate({ inputRange: [0, 4], outputRange: [0.0001, 1] }) }] }} />}
          {wide > 0 && SIZES.map(([t], i) => <View key={t} pointerEvents="none" style={{ position: 'absolute', left: 19 + ((wide - 44) * i) / 4, top: 19, width: 6, height: 6, borderRadius: 3, backgroundColor: i < at ? colors.ink : '#C9C3B5' }} />)}
          {wide > 0 && <Animated.View pointerEvents="none" style={{ position: 'absolute', left: 9, top: 9, width: 26, height: 26, borderRadius: 13, backgroundColor: colors.card, elevation: 3, shadowColor: colors.text, transform: [{ translateX: v.interpolate({ inputRange: [0, 4], outputRange: [0, wide - 44] }) }] }} />}
        </View>
        <Text allowFontScaling={false} style={{ width: 22, textAlign: 'center', fontFamily: fonts.serif, fontSize: 29, color: colors.text }}>A</Text>
      </View>
      <Text style={{ marginTop: 6, textAlign: 'center', fontFamily: fonts.sans, fontSize: 14, color: colors.inkSoft }}>{SIZES[at][0]}</Text>
    </>
  );
}

/** Every note, out of the app: as one text file, or as a zip with a folder for each stack. */
async function share(each: boolean) {
  const notes = [...useStore.getState().notes].sort((a, b) => a.folder.localeCompare(b.folder) || b.updatedAt - a.updatedAt);
  if (!notes.length) { Alert.alert('No notes yet'); return; }
  try {
    const file = `${FS.cacheDirectory}${each ? 'Xchilp notes.zip' : 'Xchilp notes.txt'}`;
    if (each) {
      const names = fileNames(notes), enc = new TextEncoder();
      const data = zip(notes.map((n, i) => ({ name: names[i], data: enc.encode(plainText(n)), at: n.updatedAt })));
      await FS.writeAsStringAsync(file, Buffer.from(data).toString('base64'), { encoding: 'base64' });
    } else await FS.writeAsStringAsync(file, notes.map(plainText).join('\n\n\n'));
    await Sharing.shareAsync(file, { mimeType: each ? 'application/zip' : 'text/plain', dialogTitle: 'Export notes' });
  } catch (e: any) { Alert.alert('The notes could not be exported', String(e?.message ?? e)); }
}
