import React, { createContext, useContext, useEffect, useRef, useState } from 'react';
import { Animated, Easing, Pressable, StyleSheet, Text, View, type GestureResponderEvent } from 'react-native';
import * as Haptics from 'expo-haptics';
import { colors, fonts } from './theme';
import { useStore } from '../store';
import { useVoice } from '../engine/voice';
import { Bloom } from './bloom';
import { BOTTOM, calm, Icon, Press } from './parts';

/** True for the page on top. Pages under it keep still. */
export const OnTop = createContext(true);

const STAGE = Easing.bezier(0.22, 0.9, 0.24, 1);

/**
 * A list screen with the New note button on it. The screen stays in place; a circle of blur and white grows out of
 * the button and covers it, and closing runs the same circle back into the button.
 */
export function ComposeHost({ children }: { children: React.ReactNode }) {
  const active = useContext(OnTop);
  // The new note is put on top while the white still covers this screen, so it stays covered until the note is there.
  const state = useStore((s) => (active || s.compose === 'solid' ? s.compose : 'idle'));
  const editing = useStore((s) => s.editing);
  const { cancel } = useVoice();
  const [size, setSize] = useState({ w: 0, h: 0 });
  const away = state !== 'idle';
  const v = useRef(new Animated.Value(0)).current;
  useEffect(() => {
    if (calm) { v.setValue(0); return; }
    if (!active) { v.setValue(0); return; }
    Animated.timing(v, { toValue: away ? 1 : 0, duration: away ? 500 : 360, easing: STAGE, useNativeDriver: true }).start();
  }, [away, active]);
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
        <Bloom state={state} centerX={cx} centerY={cy} calm={calm} jump={!active} style={StyleSheet.absoluteFill} />
      </View>
      {(state === 'open' || state === 'hear') && <Pressable onPress={cancel} accessibilityRole="button" accessibilityLabel="Close New note" style={StyleSheet.absoluteFill} />}
      <Heard on={state === 'hear'} />
      {!editing && <ComposeButton state={state} />}
    </View>
  );
}

/** The blue button. Tap: it turns into the mic with a pen above it. Hold, or tap the mic: it listens. */
function ComposeButton({ state }: { state: string }) {
  const { listen, letGo, finish, cancel } = useVoice();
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
        <MicKey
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
        />
      </View>
    </View>
  );
}

type Face = 'compose' | 'mic' | 'stop';

/**
 * The round button itself, the same one on every screen. A tap is a tap. Held for a quarter of a second it starts
 * listening, turns red and swells so it can be seen around the finger; letting go finishes.
 */
export function MicKey({ face, label, tap, hold, letGo, slip, disabled }: { face: Face; label: string; tap: () => void; hold: () => void; letGo: () => void; slip?: () => void; disabled?: boolean }) {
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
    if (face === 'stop') return;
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
      onPress={() => { if (isHeld.current || Date.now() - ended.current < 500) return; tap(); }}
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

/** The words, large and black over the white, as they are said. */
function Heard({ on }: { on: boolean }) {
  const phase = useStore((s) => s.phase);
  const spoken = useStore((s) => s.spoken);
  const live = useStore((s) => s.live);
  const v = useRef(new Animated.Value(0)).current;
  useEffect(() => { Animated.timing(v, { toValue: on ? 1 : 0, duration: on ? 280 : 200, easing: Easing.out(Easing.quad), useNativeDriver: true }).start(); }, [on]);
  const words = on ? [...spoken, live].join(' ').split(/\s+/).filter(Boolean) : [];
  const from = Math.max(0, words.length - 40);   // a long talk keeps its newest lines in view
  return (
    <Animated.View pointerEvents="none" importantForAccessibility={on ? 'auto' : 'no-hide-descendants'} style={{ position: 'absolute', left: 24, right: 24, bottom: BOTTOM + 96, opacity: v, transform: [{ translateY: v.interpolate({ inputRange: [0, 1], outputRange: [calm ? 0 : 10, 0] }) }] }}>
      <View style={{ flexDirection: 'row', alignItems: 'center', gap: 8, marginBottom: 10 }}>
        <View style={{ width: 8, height: 8, borderRadius: 4, backgroundColor: colors.live }} />
        <Text style={{ fontFamily: fonts.sans, fontSize: 13, color: colors.inkSoft }}>{phase === 'listening' ? 'Listening' : phase === 'transcribing' ? 'Writing it down' : 'One moment'}</Text>
      </View>
      <View accessible accessibilityLabel={words.join(' ')} style={{ flexDirection: 'row', flexWrap: 'wrap', columnGap: 8, minHeight: 40 }}>
        {words.slice(from).map((w, i) => <Word key={from + i} text={w} order={i} />)}
      </View>
    </Animated.View>
  );
}

/** A word coming up out of the white. Words that arrive together follow one another. */
let lastWord = 0;
function Word({ text }: { text: string; order: number }) {
  const v = useRef(new Animated.Value(0)).current;
  useEffect(() => {
    const now = Date.now();
    lastWord = Math.max(now, lastWord + 60);
    Animated.timing(v, { toValue: 1, delay: Math.min(900, lastWord - now), duration: 260, easing: Easing.out(Easing.quad), useNativeDriver: true }).start();
  }, []);
  return <Animated.Text style={{ fontFamily: fonts.serif, fontSize: 32, lineHeight: 40, letterSpacing: -0.2, color: colors.text, opacity: v, transform: [{ translateY: v.interpolate({ inputRange: [0, 1], outputRange: [calm ? 0 : 6, 0] }) }] }}>{text}</Animated.Text>;
}
