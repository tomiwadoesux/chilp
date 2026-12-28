import React, { createContext, useContext, useEffect, useMemo, useRef, useState } from 'react';
import { Animated, BackHandler, Easing, Pressable, StyleSheet, Text, View, type GestureResponderEvent } from 'react-native';
import * as Haptics from 'expo-haptics';
import { colors, fonts } from './theme';
import { useStore } from '../store';
import { useVoice } from '../engine/voice';
import { Bloom } from './bloom';
import { BOTTOM, calm, ChipIcon, Icon, Press, TOP } from './parts';
import { level } from './level';
import { blocksOf, cellsFrom, parseAddTo } from '../core/format';
import { Table } from './written';

/** True for the page on top. Pages under it keep still. */
export const OnTop = createContext(true);

const STAGE = Easing.bezier(0.22, 0.9, 0.24, 1);

/**
 * A list screen with the New note button on it. The screen stays in place; a circle of blur and white grows out of
 * the button and covers it, and closing runs the same circle back into the button.
 */
export function ComposeHost({ children, search }: { children: React.ReactNode; /** The button asks Search again instead of making a note. */ search?: boolean }) {
  const active = useContext(OnTop);
  // The new note is put on top while the white still covers this screen, so it stays covered until the note is there.
  const state = useStore((s) => (search && s.compose === 'solid' ? 'idle' : active || s.compose === 'solid' ? s.compose : 'idle'));
  const editing = useStore((s) => s.editing);
  const { cancel, askCancel } = useVoice();
  const [size, setSize] = useState({ w: 0, h: 0 });
  const away = state !== 'idle';
  const v = useRef(new Animated.Value(0)).current;
  useEffect(() => {
    if (calm) { v.setValue(0); return; }
    if (!active) { v.setValue(0); return; }
    Animated.timing(v, { toValue: away ? 1 : 0, duration: away ? 500 : 360, easing: STAGE, useNativeDriver: true }).start();
  }, [away, active]);
  // The phone's own Back is "never mind" while the button is open or listening.
  useEffect(() => {
    if (!active || (state !== 'open' && state !== 'hear' && state !== 'ask')) return;
    const sub = BackHandler.addEventListener('hardwareBackPress', () => { if (state === 'ask') askCancel(); else cancel(); return true; });
    return () => sub.remove();
  }, [state, active]);
  // The button's own centre, from where it is laid out below.
  const cx = size.w - 16 - 28, cy = size.h - BOTTOM - 28;
  return (
    <View collapsable={false} style={{ flex: 1, backgroundColor: colors.paper }} onLayout={(e) => setSize({ w: e.nativeEvent.layout.width, h: e.nativeEvent.layout.height })}>
      <Animated.View
        collapsable={false}
        pointerEvents={away ? 'none' : 'auto'}
        importantForAccessibility={away ? 'no-hide-descendants' : 'auto'}
        style={[StyleSheet.absoluteFill, { backgroundColor: colors.paper, transformOrigin: [cx, cy, 0], transform: [{ scale: v.interpolate({ inputRange: [0, 1], outputRange: [1, 0.97] }) }] }]}
      >
        {children}
      </Animated.View>
      {/* A view of Android's own takes every touch it covers, so it sits inside one that takes none. */}
      <View collapsable={false} pointerEvents="none" importantForAccessibility="no-hide-descendants" style={StyleSheet.absoluteFill}>
        <Bloom state={state === 'ask' ? 'hear' : state} centerX={cx} centerY={cy} calm={calm} jump={!active} style={StyleSheet.absoluteFill} />
      </View>
      {(state === 'open' || state === 'hear') && <Pressable onPress={cancel} accessibilityRole="button" accessibilityLabel="Close New note" style={StyleSheet.absoluteFill} />}
      {state === 'ask' && <Pressable onPress={askCancel} accessible={false} style={StyleSheet.absoluteFill} />}
      <Heard on={state === 'hear'} tall={size.h} />
      <Asking on={state === 'ask'} />
      {!editing && <ComposeButton state={state} search={!!search} />}
    </View>
  );
}

/** The blue button. Tap: it turns into the mic with a pen above it. Hold, or tap the mic: it listens. */
function ComposeButton({ state, search }: { state: string; search: boolean }) {
  const { listen, letGo, finish, cancel, seek, askLetGo, askDone } = useVoice();
  const asking = search || state === 'ask';
  const open = state === 'open';
  const from = useRef('idle');
  const v = useRef(new Animated.Value(0)).current;
  useEffect(() => {
    if (calm) Animated.timing(v, { toValue: open ? 1 : 0, duration: 180, useNativeDriver: true }).start();
    else if (open) Animated.spring(v, { toValue: 1, tension: 170, friction: 13, useNativeDriver: true }).start();
    else Animated.timing(v, { toValue: 0, duration: 200, easing: Easing.out(Easing.quad), useNativeDriver: true }).start();
  }, [open]);
  return (
    // Tall enough to hold the pen too: Android gives no touches to anything outside its parent.
    <View pointerEvents="box-none" style={{ position: 'absolute', right: 16, bottom: BOTTOM, width: 56, height: 124 }}>
      <Animated.View
        pointerEvents={open ? 'auto' : 'none'}
        importantForAccessibility={open ? 'auto' : 'no-hide-descendants'}
        style={{ position: 'absolute', left: 0, bottom: 0, opacity: v.interpolate({ inputRange: [0, 0.5, 1], outputRange: [0, 1, 1], extrapolate: 'clamp' }), transform: [{ translateY: v.interpolate({ inputRange: [0, 1], outputRange: [calm ? -68 : 0, -68] }) }, { scale: v.interpolate({ inputRange: [0, 1], outputRange: [calm ? 1 : 0.6, 1] }) }] }}
      >
        <Press onPress={() => { void Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light); useStore.getState().pen(); }} label="Type a new note" scale={0.92} style={{ width: 56, height: 56, borderRadius: 28, backgroundColor: '#FFFFFF', alignItems: 'center', justifyContent: 'center', elevation: 6, shadowColor: colors.ink }}>
          <Icon name="pencil" size={22} />
        </Press>
      </Animated.View>
      <View style={{ position: 'absolute', left: 0, bottom: 0 }}>
        {asking ? (
          <MicKey face={state === 'ask' ? 'stop' : 'mic'} label={state === 'ask' ? 'Stop' : 'Ask again'} always tap={() => (state === 'ask' ? askDone() : seek())} hold={seek} letGo={askLetGo} />
        ) : <MicKey
          face={state === 'idle' ? 'compose' : state === 'hear' ? 'stop' : 'mic'}
          label={state === 'hear' ? 'Stop' : open ? 'Say a new note' : 'New note'}
          tap={() => {
            if (state === 'idle') { void Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light); useStore.getState().set({ compose: 'open' }); }
            else if (state === 'open') listen();
            else if (state === 'hear') finish();
          }}
          hold={() => { from.current = state; listen(); }}
          letGo={letGo}
          // On the open mic a tap means listen, which it is already doing. On New note a tap means open.
          slip={() => { if (from.current === 'idle') { cancel(); useStore.getState().set({ compose: 'open' }); } }}
        />}
      </View>
    </View>
  );
}

type Face = 'compose' | 'mic' | 'stop';

/**
 * The round button itself, the same one on every screen. A tap is a tap. Held for a quarter of a second it starts
 * listening, turns red and swells so it can be seen around the finger; letting go finishes.
 */
export function MicKey({ face, label, tap, hold, letGo, slip, disabled, always }: { face: Face; label: string; /** A tap starts it whatever Settings says. */ always?: boolean; tap: () => void; hold: () => void; letGo: () => void; slip?: () => void; disabled?: boolean }) {
  const [held, setHeld] = useState(false);
  const isHeld = useRef(false);
  const ended = useRef(0);
  /** When the finger really came down, by the screen's own clock. */
  const landed = useRef(0);
  const timer = useRef<ReturnType<typeof setTimeout> | null>(null);
  const size = useRef(new Animated.Value(1)).current;
  const lean = useRef(new Animated.Value(0)).current;
  const red = held || face === 'stop';
  const rest = !calm && face === 'stop' ? 1.08 : 1;

  const spring = (to: number, tension = 210, friction = 10) => Animated.spring(size, { toValue: to, tension, friction, useNativeDriver: true });
  useEffect(() => { if (!isHeld.current) spring(rest).start(); }, [rest]);
  useEffect(() => () => { if (timer.current) clearTimeout(timer.current); }, []);

  const down = (e: GestureResponderEvent) => {
    landed.current = e.nativeEvent.timestamp;
    if (!calm) Animated.timing(size, { toValue: 0.93 * rest, duration: 80, useNativeDriver: true }).start();
    // "Tap only" in Settings: a long press is just a slow tap.
    if (face === 'stop' || useStore.getState().prefs.talk === 'tap') return;
    timer.current = setTimeout(() => {
      isHeld.current = true; setHeld(true);
      if (calm) { size.setValue(1.7); lean.setValue(1); }
      else Animated.parallel([spring(1.7, 230, 11), Animated.spring(lean, { toValue: 1, tension: 230, friction: 14, useNativeDriver: true })]).start();
      hold();
    }, 260);
  };
  const up = (e: GestureResponderEvent) => {
    if (timer.current) { clearTimeout(timer.current); timer.current = null; }
    if (isHeld.current) { isHeld.current = false; ended.current = Date.now(); setHeld(false);
      // A busy phone can hear of a quick tap late and take it for a hold. The screen's clock knows better: then it carries on as a tap would.
      if (e.nativeEvent.timestamp - landed.current < 240) slip?.(); else letGo();
    }
    Animated.parallel([spring(1), Animated.spring(lean, { toValue: 0, tension: 210, friction: 16, useNativeDriver: true })]).start();
  };
  const glyph: Face = held ? 'mic' : face;
  return (
    <Pressable
      onPressIn={down}
      onPressOut={up}
      onPress={() => { if (isHeld.current || Date.now() - ended.current < 500) return;
        // "Hold only" in Settings: the mic does not start on a tap.
        if (!always && face === 'mic' && useStore.getState().prefs.talk === 'hold') return;
        tap(); }}
      disabled={disabled}
      pressRetentionOffset={300}
      accessibilityRole="button"
      accessibilityLabel={label}
      style={{ width: 56, height: 56 }}
    >
      <Animated.View style={{ width: 56, height: 56, borderRadius: 28, backgroundColor: red ? colors.live : colors.ink, alignItems: 'center', justifyContent: 'center', elevation: 8, shadowColor: red ? colors.live : colors.ink, opacity: disabled ? 0.55 : 1, transform: [
        // Swollen, it leans away from the corner so all of it stays on the screen.
        { translateX: lean.interpolate({ inputRange: [0, 1], outputRange: [0, -9] }) },
        { translateY: lean.interpolate({ inputRange: [0, 1], outputRange: [0, -11] }) },
        { scale: size },
      ] }}>
        {(['compose', 'mic', 'stop'] as const).map((n) => <Glyph key={n} name={n} on={glyph === n} />)}
      </Animated.View>
    </Pressable>
  );
}

function Glyph({ name, on }: { name: Face; on: boolean }) {
  const v = useRef(new Animated.Value(on ? 1 : 0)).current;
  useEffect(() => {
    if (calm) Animated.timing(v, { toValue: on ? 1 : 0, duration: 120, useNativeDriver: true }).start();
    else Animated.spring(v, { toValue: on ? 1 : 0, tension: 220, friction: 14, useNativeDriver: true }).start();
  }, [on]);
  return (
    <Animated.View style={{ position: 'absolute', opacity: v.interpolate({ inputRange: [0, 1], outputRange: [0, 1], extrapolate: 'clamp' }), transform: [{ scale: v.interpolate({ inputRange: [0, 1], outputRange: [calm ? 1 : 0.5, 1] }) }] }}>
      <Icon name={name} size={24} color={colors.paper} />
    </Animated.View>
  );
}

/** Where the next word will go: a short red line that moves with the voice. It goes grey when the phone has stopped listening. */
function Cursor({ on, size, line }: { on: boolean; size: number; line: number }) {
  return (
    <View style={{ height: line, justifyContent: 'center' }}>
      <Animated.View style={{ width: 3.5, height: size * 0.9, borderRadius: 1.75, backgroundColor: on ? colors.live : '#A8A398', transform: [{ scaleY: on && !calm ? level.interpolate({ inputRange: [0, 1], outputRange: [0.62, 1.17] }) : 0.9 }] }} />
    </View>
  );
}

/** By age: how large a line is, and how strong. The newest is full size and black. */
const SCALE = [1, 0.8, 0.66, 0.56], INK = [1, 0.58, 0.36, 0];
const rise = (age: number, line: number) => SCALE.slice(0, Math.min(age, 3)).reduce((y, k) => y + k * line, 0);

/**
 * The words in lines. Only the line being said is large and black. The ones before it step up above it, smaller and greyer,
 * and after two of those they are gone. `top`: the first line keeps its place instead, and the newest goes down under it.
 */
export function SpokenLines({ words, listening, size = 32, line = 40, hint, top }: { words: string[]; listening: boolean; size?: number; line?: number; hint?: string; top?: boolean }) {
  /** The first word of each line, as the phone itself breaks them. */
  const [first, setFirst] = useState<number[]>([0]);
  const starts = words.length ? first.filter((k) => k < words.length) : [0];
  const text = { fontFamily: fonts.serif, fontSize: size, lineHeight: line, letterSpacing: -0.3, includeFontPadding: false } as const;
  const down = useRef(new Animated.Value(0)).current;
  const n = starts.length;
  useEffect(() => {
    if (!words.length) { setFirst([0]); down.setValue(0); return; }
    Animated.timing(down, { toValue: top ? rise(Math.min(n - 1, 2), line) : 0, duration: calm ? 0 : 500, easing: STAGE, useNativeDriver: true }).start();
  }, [n, !words.length]);
  return (
    <View accessible accessibilityLiveRegion="polite" accessibilityLabel={words.join(' ') || hint || (listening ? 'Listening' : 'One moment')} style={{ height: line }}>
      {/* Never seen: it only tells where the lines break, with room left for the red line. */}
      <View importantForAccessibility="no-hide-descendants" pointerEvents="none" style={{ position: 'absolute', left: 0, right: 12, top: 0, opacity: 0 }}>
        <Text allowFontScaling={false} onTextLayout={(e) => {
          const out: number[] = [];
          let k = 0;
          for (const l of e.nativeEvent.lines) { const c = l.text.trim().split(/\s+/).filter(Boolean).length; if (c) out.push(k); k += c; }
          if (out.length && out.join() !== first.join()) setFirst(out);
        }} style={text}>{words.join(' ')}</Text>
      </View>
      <Animated.View style={{ position: 'absolute', left: 0, right: 0, top: 0, height: line, transform: [{ translateY: down }] }}>
        {starts.map((a, i) => (
          <Line key={i} age={n - 1 - i} line={line}>
            {words.slice(a, starts[i + 1] ?? words.length).map((w, k) => <Word key={a + k} text={w} size={size} line={line} />)}
            {i === n - 1 && <Cursor on={listening} size={size} line={line} />}
            {!words.length && !!hint && <Text allowFontScaling={false} numberOfLines={1} style={[text, { color: '#A9A498' }]}>{hint}</Text>}
          </Line>
        ))}
      </Animated.View>
    </View>
  );
}

function Line({ age, line, children }: { age: number; line: number; children: React.ReactNode }) {
  const v = useRef(new Animated.Value(Math.min(age, 3))).current;
  useEffect(() => { Animated.timing(v, { toValue: Math.min(age, 3), duration: calm ? 0 : 500, easing: STAGE, useNativeDriver: true }).start(); }, [age]);
  const at = [0, 1, 2, 3];
  return (
    <Animated.View style={{ position: 'absolute', left: 0, bottom: 0, height: line, flexDirection: 'row', columnGap: 8, opacity: v.interpolate({ inputRange: at, outputRange: INK }), transformOrigin: ['0%', '100%', 0], transform: [{ translateY: v.interpolate({ inputRange: at, outputRange: at.map((a) => -rise(a, line)) }) }, { scale: v.interpolate({ inputRange: at, outputRange: SCALE }) }] }}>
      {children}
    </Animated.View>
  );
}

/** "In my TTG notes, add…": the note it will go to shows at the top while it is still being said, and a table fills in. */
function GoesTo({ words }: { words: string[] }) {
  const notes = useStore((s) => s.notes);
  const said = words.join(' ');
  const to = useMemo(() => {
    const full = parseAddTo(said)[0];
    const name = full?.name ?? said.match(/^(?:in|to|on) (?:my |the )(.+?)(?:[,.:]|$)/i)?.[1];
    if (!name) return null;
    const plain = (t: string) => t.toLowerCase().replace(/[^\p{L}\p{N} ]/gu, '').replace(/ (?:notes?|list)$/, '').trim();
    const n = plain(name) ? [...notes].sort((a, b) => b.updatedAt - a.updatedAt).find((x) => plain(x.title) === plain(name)) : undefined;
    return n ? { n, text: full?.text ?? '' } : null;
  }, [said, notes]);
  const v = useRef(new Animated.Value(0)).current;
  useEffect(() => { Animated.timing(v, { toValue: to ? 1 : 0, duration: 320, easing: STAGE, useNativeDriver: true }).start(); }, [!!to]);
  if (!to) return null;
  const last = blocksOf(to.n.body ?? '').filter((b) => b.k !== 'gap').pop();
  const table = to.n.kind === 'text' && last?.k === 'table' ? last : null;
  return (
    <Animated.View style={{ position: 'absolute', left: 24, right: 24, top: TOP + 66, opacity: v, transform: [{ translateY: v.interpolate({ inputRange: [0, 1], outputRange: [calm ? 0 : -8, 0] }) }] }}>
      <Text style={{ fontFamily: fonts.sans, fontSize: 13, lineHeight: 18, color: colors.inkSoft }}>Goes to</Text>
      <View style={{ flexDirection: 'row', alignItems: 'baseline', gap: 12, marginBottom: 12 }}>
        <Text numberOfLines={1} style={{ flex: 1, fontFamily: fonts.serifBold, fontSize: 28, lineHeight: 34, color: colors.text }}>{to.n.title}</Text>
        <Text style={{ fontFamily: fonts.sans, fontSize: 13, color: colors.inkSoft }}>in {to.n.folder}</Text>
      </View>
      {table && <Table table={{ ...table, rows: [...table.rows.slice(-1), ...(to.text ? [cellsFrom(to.text, table.head.length)] : [])] }} faded={table.rows.length ? 1 : undefined} />}
    </Animated.View>
  );
}

/** Talking into the New note button. The line being said stays in the middle of the screen. */
function Heard({ on, tall }: { on: boolean; tall: number }) {
  const phase = useStore((s) => s.phase);
  const spoken = useStore((s) => s.spoken);
  const live = useStore((s) => s.live);
  const v = useRef(new Animated.Value(0)).current;
  useEffect(() => { Animated.timing(v, { toValue: on ? 1 : 0, duration: on ? 280 : 200, easing: Easing.out(Easing.quad), useNativeDriver: true }).start(); }, [on]);
  const words = on ? [...spoken, live].join(' ').split(/\s+/).filter(Boolean) : [];
  return (
    <>
    <Animated.View pointerEvents="none" importantForAccessibility={on ? 'auto' : 'no-hide-descendants'} style={{ position: 'absolute', left: 24, right: 24, top: tall * 0.5 - 40, opacity: v }}>
      <SpokenLines words={words} listening={phase === 'listening'} />
    </Animated.View>
    <Animated.View pointerEvents="none" style={[StyleSheet.absoluteFill, { opacity: v }]}>{on && <GoesTo words={words} />}</Animated.View>
    </>
  );
}

/** Asking Search something: the words start at the top, where the question stays once it is answered. */
function Asking({ on }: { on: boolean }) {
  const { askCancel, askType } = useVoice();
  const phase = useStore((s) => s.phase);
  const asked = useStore((s) => s.asked);
  const live = useStore((s) => s.live);
  const v = useRef(new Animated.Value(0)).current;
  useEffect(() => { Animated.timing(v, { toValue: on ? 1 : 0, duration: on ? 280 : 180, easing: Easing.out(Easing.quad), useNativeDriver: true }).start(); }, [on]);
  const words = on ? [...asked, live].join(' ').split(/\s+/).filter(Boolean) : [];
  return (
    <Animated.View pointerEvents={on ? 'box-none' : 'none'} importantForAccessibility={on ? 'auto' : 'no-hide-descendants'} style={[StyleSheet.absoluteFill, { opacity: v }]}>
      <View pointerEvents="none" style={{ position: 'absolute', left: 24, right: 24, top: TOP + 53 }}>
        <SpokenLines words={words} listening={phase === 'listening'} size={29} line={38} hint="What are you looking for?" top />
      </View>
      <View pointerEvents="box-none" style={{ position: 'absolute', left: 16, top: TOP }}><ChipIcon name="chevL" label="Back" onPress={askCancel} /></View>
      <View pointerEvents="box-none" style={{ position: 'absolute', left: 16, right: 82, bottom: BOTTOM + 6 }}>
        <Press onPress={askType} scale={0.98} label="Type instead" style={{ height: 44, borderRadius: 22, flexDirection: 'row', alignItems: 'center', gap: 10, paddingLeft: 16, paddingRight: 14, backgroundColor: 'rgba(253,252,249,0.96)', borderWidth: StyleSheet.hairlineWidth, borderColor: 'rgba(22,24,29,0.12)' }}>
          <Icon name="search" size={18} color={colors.inkSoft} />
          <Text style={{ flex: 1, fontFamily: fonts.sans, fontSize: 16, color: colors.inkSoft }}>Type instead</Text>
          <Icon name="keyboard" size={20} width={1.8} />
        </Press>
      </View>
    </Animated.View>
  );
}

/** A word coming up out of the white. Words that arrive together follow one another. */
let lastWord = 0;
function Word({ text, size = 32, line = 40 }: { text: string; size?: number; line?: number }) {
  const v = useRef(new Animated.Value(0)).current;
  useEffect(() => {
    const now = Date.now();
    lastWord = Math.max(now, lastWord + 60);
    Animated.timing(v, { toValue: 1, delay: Math.min(900, lastWord - now), duration: 260, easing: Easing.out(Easing.quad), useNativeDriver: true }).start();
  }, []);
  return <Animated.Text allowFontScaling={false} style={{ includeFontPadding: false, fontFamily: fonts.serif, fontSize: size, lineHeight: line, letterSpacing: -0.3, color: colors.text, opacity: v, transform: [{ translateY: v.interpolate({ inputRange: [0, 1], outputRange: [calm ? 0 : 6, 0] }) }] }}>{text}</Animated.Text>;
}
