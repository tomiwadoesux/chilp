import React, { useEffect, useRef, useState } from 'react';
import { Animated, Easing, Pressable, Text, View } from 'react-native';
import * as Haptics from 'expo-haptics';
import { colors, fonts } from './theme';
import { useStore, hintsFor } from '../store';
import { calm, Press } from './parts';
import { useVoice } from '../engine/voice';

/**
 * The one line the app says back, on every screen, just above the bottom bar (board 32). It only ever says what it did,
 * what it is asking, or what can be said next. It never remarks on what was written.
 *
 * A red cursor at its left blinks while the app is listening and goes grey when it has stopped. The words type in over
 * about half a second, with three light taps as they start and one firm tap as they finish. A question gets one Yes.
 * After a while with nothing said, it shows three things that would work on this screen.
 */
export function ReplyPill({ noteId = '', inset = true }: { noteId?: string; inset?: boolean }) {
  const phase = useStore((s) => s.phase);
  const change = useStore((s) => s.change);
  const note = useStore((s) => s.lastNote);
  const error = useStore((s) => s.error);
  const live = useStore((s) => s.live);
  const composing = useStore((s) => s.compose !== 'idle');
  const prefs = useStore((s) => s.prefs);
  const voice = useVoice();
  const listening = phase === 'listening' && !composing;
  const busy = (phase === 'transcribing' || phase === 'thinking') && !composing;
  const asks = note.endsWith('?');
  // Yes only answers a yes-or-no question; "which one?" wants a name.
  const yesable = asks && !/\b(?:which|what|who|where|when|how)\b/i.test(note);
  const text = composing ? '' : error || note || change;
  const canUndo = !error && phase === 'idle' && !!change && !asks;
  const [hint, setHint] = useState('');
  const [typed, setTyped] = useState(0);
  const [taps, setTaps] = useState(0);
  const shown = useRef('');
  if (text && text !== shown.current) shown.current = text;

  // The line types in, one letter every 18 ms, with three light taps first and one firm tap at the end.
  useEffect(() => {
    let stop = false; const timers: ReturnType<typeof setTimeout>[] = [];
    if (!text) { setTyped(0); setTaps(0); return; }
    if (calm) { setTyped(text.length); return; }
    setTyped(0);
    const tap = (n: number, at: number) => timers.push(setTimeout(() => { if (stop) return; setTaps(n); if (prefs.buzz) void Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light); }, at));
    if (prefs.buzz) { tap(3, 0); tap(2, 90); tap(1, 180); }
    timers.push(setTimeout(() => { if (stop) return; setTaps(0); let i = 0; const tick = () => { if (stop) return; i += 1; setTyped(i); if (i < text.length) timers.push(setTimeout(tick, 18)); else if (prefs.written) void Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Medium); }; tick(); }, prefs.buzz ? 270 : 0));
    if (asks) void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Warning);
    return () => { stop = true; timers.forEach(clearTimeout); };
  }, [text]);

  // A change stays while it can be undone. Anything else is read, then out of the way. Then, after quiet, three hints.
  useEffect(() => {
    setHint('');
    if (composing) return;
    const timers: ReturnType<typeof setTimeout>[] = [];
    // While the mic is on, a reply shows for a moment as it lands, then the live words come back.
    if (phase === 'listening') {
      if (note && !error) timers.push(setTimeout(() => { if (useStore.getState().phase === 'listening') useStore.getState().set({ lastNote: '' }); }, asks ? 10000 : 4000));
      return () => timers.forEach(clearTimeout);
    }
    if (phase !== 'idle') return;
    if (!change && note) timers.push(setTimeout(() => useStore.getState().set({ transcript: '', lastNote: '', error: '' }), asks ? 12000 : 5000));
    timers.push(setTimeout(() => { const s = useStore.getState(); if (s.phase === 'idle' && !s.lastNote) { setHint(hintsFor(s).join(' · ')); timers.push(setTimeout(() => setHint(''), 12000)); } }, note || change ? 40000 : 20000));
    return () => timers.forEach(clearTimeout);
  }, [phase, change, note, error, composing]);

  const hinting = !text && !busy && !listening && !!hint;
  const on = !!text || listening || busy || hinting;
  const v = useRef(new Animated.Value(on ? 1 : 0)).current;
  useEffect(() => { Animated.timing(v, { toValue: on ? 1 : 0, duration: on ? 240 : 160, easing: Easing.out(Easing.cubic), useNativeDriver: true }).start(); }, [on]);
  const blink = useRef(new Animated.Value(1)).current;
  useEffect(() => {
    if (!listening || calm) { blink.setValue(1); return; }
    const loop = Animated.loop(Animated.sequence([Animated.timing(blink, { toValue: 0.25, duration: 500, useNativeDriver: true }), Animated.timing(blink, { toValue: 1, duration: 500, useNativeDriver: true })]));
    loop.start(); return () => loop.stop();
  }, [listening]);

  const s = shown.current, n = Math.min(typed, s.length), dot = s.indexOf('.');
  const head = dot >= 0 && dot < 28 ? Math.min(n, dot + 1) : 0;
  const done = typed >= s.length;
  return (
    <Animated.View pointerEvents={on ? 'auto' : 'none'} importantForAccessibility={on ? 'auto' : 'no-hide-descendants'} accessibilityLiveRegion="polite" accessibilityLabel={hinting ? `You can say: ${hint}` : listening && !text ? 'Listening' : shown.current} style={{ marginHorizontal: inset ? 16 : 0, minHeight: 44, borderRadius: 22, paddingVertical: 10, paddingLeft: 14, paddingRight: (canUndo || yesable) && done ? 6 : 16, flexDirection: 'row', alignItems: 'center', gap: 10, backgroundColor: 'rgba(253,252,249,0.96)', borderWidth: 1, borderColor: 'rgba(255,255,255,0.9)', elevation: on ? 3 : 0, shadowColor: colors.ink, opacity: v, transform: [{ translateY: v.interpolate({ inputRange: [0, 1], outputRange: [calm ? 0 : 8, 0] }) }] }}>
      {/* A tap on the pill while it listens ends the talk (board 32). */}
      {listening && <Pressable accessibilityLabel="Stop listening" onPress={() => { if (useStore.getState().phase === 'listening') voice.toggle(); }} style={{ position: 'absolute', left: 0, right: 0, top: 0, bottom: 0, borderRadius: 22 }} />}
      <Animated.View style={{ width: 3, height: 18, borderRadius: 2, backgroundColor: listening ? colors.live : '#B9B4A8', opacity: blink }} />
      <Text numberOfLines={asks ? 3 : 2} style={{ flex: 1, fontFamily: fonts.sans, fontSize: 15, lineHeight: 20, color: colors.text }}>
        {hinting ? <><Text style={{ color: colors.inkSoft }}>You can say: </Text>{hint.split(' · ').map((h, i) => <Text key={i} style={{ fontFamily: fonts.sansMed }}>{i ? <Text style={{ color: colors.inkSoft, fontFamily: fonts.sans }}> · </Text> : null}{h}</Text>)}</>
          : busy && !text ? <Text style={{ color: colors.inkSoft }}>Writing</Text>
          : listening && !text ? <Text style={{ color: live ? colors.text : colors.inkSoft }}>{live || 'Listening'}</Text>
          : <><Text style={{ fontFamily: fonts.sansBold }}>{s.slice(0, head)}</Text>{s.slice(head, n)}</>}
      </Text>
      {yesable && done && !!text && <Press onPress={() => useStore.getState().tell('yes')} label="Yes" style={{ height: 32, borderRadius: 16, paddingHorizontal: 14, justifyContent: 'center', borderWidth: 1, borderColor: 'rgba(25,56,130,0.18)' }}><Text style={{ fontFamily: fonts.sansBold, fontSize: 14, color: colors.ink }}>Yes</Text></Press>}
      {canUndo && done && <Press onPress={() => { if (useStore.getState().undo(noteId)) void Haptics.selectionAsync(); }} label="Undo" style={{ height: 32, borderRadius: 16, paddingHorizontal: 14, justifyContent: 'center', borderWidth: 1, borderColor: 'rgba(25,56,130,0.18)' }}><Text style={{ fontFamily: fonts.sansBold, fontSize: 14, color: colors.ink }}>Undo</Text></Press>}
      <View pointerEvents="none" style={{ position: 'absolute', right: 8, top: -7, flexDirection: 'row', gap: 3 }}>
        {[0, 1, 2].map((i) => <View key={i} style={{ width: 5, height: 5, borderRadius: 3, backgroundColor: colors.ink, opacity: taps > 0 && i >= 3 - taps ? 0.85 : 0 }} />)}
      </View>
    </Animated.View>
  );
}
