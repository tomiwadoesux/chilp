import React, { createContext, useContext, useEffect, useRef, useState } from 'react';
import { Animated, BackHandler, Easing, Pressable, StyleSheet, Text, View, type GestureResponderEvent } from 'react-native';
import * as Haptics from 'expo-haptics';
import { colors, fonts } from './theme';
import { useStore } from '../store';
import { useVoice } from '../engine/voice';
import { Bloom } from './bloom';
import { BOTTOM, calm, ChipIcon, Icon, Press, TOP } from './parts';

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

/** Where the next word will go: a short red line that beats while the phone is listening, and goes grey when it has stopped. */
export function Cursor({ on, size = 32, line = 40 }: { on: boolean; size?: number; line?: number }) {
  const v = useRef(new Animated.Value(1)).current;
  useEffect(() => {
    if (!on || calm) { v.setValue(1); return; }
    const beat = Animated.loop(Animated.sequence([
      Animated.timing(v, { toValue: 0.35, duration: 310, easing: Easing.inOut(Easing.quad), useNativeDriver: true }),
      Animated.timing(v, { toValue: 1, duration: 310, easing: Easing.inOut(Easing.quad), useNativeDriver: true }),
    ]));
    beat.start();
    return () => beat.stop();
  }, [on]);
  return (
    <View style={{ height: line, justifyContent: 'center' }}>
      <Animated.View style={{ width: 3, height: size * 0.9, borderRadius: 1.5, backgroundColor: on ? colors.live : '#A8A398', opacity: v, transform: [{ scaleY: v.interpolate({ inputRange: [0.35, 1], outputRange: [0.8, 1] }) }] }} />
    </View>
  );
}

/** The words, large and black over the white, as they are said. They start in the middle of the screen and go down; a long
 *  talk moves up, so its newest line always stays clear of the button. */
function Heard({ on, tall }: { on: boolean; tall: number }) {
  const phase = useStore((s) => s.phase);
  const spoken = useStore((s) => s.spoken);
  const live = useStore((s) => s.live);
  const v = useRef(new Animated.Value(0)).current;
  const up = useRef(new Animated.Value(0)).current;
  const from = tall * 0.44, room = tall - BOTTOM - 96 - from;
  useEffect(() => { Animated.timing(v, { toValue: on ? 1 : 0, duration: on ? 280 : 200, easing: Easing.out(Easing.quad), useNativeDriver: true }).start(); if (on) up.setValue(0); }, [on]);
  const words = on ? [...spoken, live].join(' ').split(/\s+/).filter(Boolean) : [];
  const first = Math.max(0, words.length - 60);
  const fit = (h: number) => Animated.timing(up, { toValue: Math.min(0, room - h), duration: 260, easing: Easing.out(Easing.cubic), useNativeDriver: true }).start();
  return (
    <Animated.View pointerEvents="none" importantForAccessibility={on ? 'auto' : 'no-hide-descendants'} style={{ position: 'absolute', left: 24, right: 24, top: from, opacity: v, transform: [{ translateY: up }] }}>
      <View accessible accessibilityLiveRegion="polite" accessibilityLabel={words.join(' ') || (phase === 'listening' ? 'Listening' : 'One moment')} onLayout={(e) => fit(e.nativeEvent.layout.height)} style={{ flexDirection: 'row', flexWrap: 'wrap', columnGap: 8 }}>
        {words.slice(first).map((w, i) => <Word key={first + i} text={w} order={i} />)}
        {on && <Cursor on={phase === 'listening'} />}
      </View>
    </Animated.View>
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
        <View accessible accessibilityLiveRegion="polite" accessibilityLabel={words.join(' ') || 'What are you looking for?'} style={{ flexDirection: 'row', flexWrap: 'wrap', columnGap: 8 }}>
          {words.map((w, i) => <Word key={i} text={w} size={31} line={38} />)}
          {on && <Cursor on={phase === 'listening'} size={31} line={38} />}
          {!words.length && <Text style={{ fontFamily: fonts.serif, fontSize: 31, lineHeight: 38, letterSpacing: -0.3, color: '#A9A498' }}>What are you looking for?</Text>}
        </View>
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
export function Word({ text, size = 32, line = 40 }: { text: string; order?: number; size?: number; line?: number }) {
  const v = useRef(new Animated.Value(0)).current;
  useEffect(() => {
    const now = Date.now();
    lastWord = Math.max(now, lastWord + 60);
    Animated.timing(v, { toValue: 1, delay: Math.min(900, lastWord - now), duration: 260, easing: Easing.out(Easing.quad), useNativeDriver: true }).start();
  }, []);
  return <Animated.Text style={{ fontFamily: fonts.serif, fontSize: size, lineHeight: line, letterSpacing: -0.2, color: colors.text, opacity: v, transform: [{ translateY: v.interpolate({ inputRange: [0, 1], outputRange: [calm ? 0 : 6, 0] }) }] }}>{text}</Animated.Text>;
}
