import React, { useEffect, useRef, useState } from 'react';
import { Animated, Easing, StyleSheet, Text, View } from 'react-native';
import { LinearGradient } from 'expo-linear-gradient';
import * as Haptics from 'expo-haptics';
import { colors, fonts } from './theme';
import { useStore } from '../store';
import { Cursor, Word } from './compose';
import { BOTTOM, calm, Press } from './parts';

/** What just changed, in a pill, with Undo. It also says when something was not understood, and then goes away. */
export function ChangePill({ noteId }: { noteId: string }) {
  const phase = useStore((s) => s.phase);
  const change = useStore((s) => s.change);
  const note = useStore((s) => s.lastNote);
  const said = useStore((s) => s.transcript);
  const error = useStore((s) => s.error);
  const composing = useStore((s) => s.compose !== 'idle');
  const text = composing || phase === 'listening' ? '' : error || (phase !== 'idle' ? 'Writing' : change || note || (said ? `“${said}”` : ''));
  const canUndo = !error && phase === 'idle' && !!change;
  // The words stay on it while it fades away.
  const [shown, setShown] = useState(text);
  if (text && text !== shown) setShown(text);
  const v = useRef(new Animated.Value(text ? 1 : 0)).current;
  useEffect(() => {
    Animated.timing(v, { toValue: text ? 1 : 0, duration: text ? 240 : 160, easing: Easing.out(Easing.cubic), useNativeDriver: true }).start();
  }, [!!text]);
  // A change stays while it can be undone. Anything else is seen, then out of the way.
  useEffect(() => {
    if (phase !== 'idle' || change || !(note || said || error)) return;
    const t = setTimeout(() => useStore.getState().set({ transcript: '', lastNote: '', error: '' }), error ? 9000 : 5000);
    return () => clearTimeout(t);
  }, [phase, change, note, said, error]);
  return (
    <Animated.View pointerEvents={text ? 'box-none' : 'none'} importantForAccessibility={text ? 'auto' : 'no-hide-descendants'} style={{ height: 44, borderRadius: 22, paddingLeft: 16, paddingRight: canUndo ? 6 : 16, flexDirection: 'row', alignItems: 'center', gap: 8, backgroundColor: 'rgba(253,252,249,0.96)', borderWidth: 1, borderColor: 'rgba(255,255,255,0.9)', elevation: text ? 3 : 0, shadowColor: colors.ink, opacity: v, transform: [{ translateY: v.interpolate({ inputRange: [0, 1], outputRange: [calm ? 0 : 8, 0] }) }] }}>
      <Text numberOfLines={1} style={{ flex: 1, fontFamily: fonts.sans, fontSize: 14, color: colors.inkSoft }}>{shown}</Text>
      {canUndo && (
        <Press onPress={() => { if (useStore.getState().undo(noteId)) void Haptics.selectionAsync(); }} label="Undo" style={{ height: 32, borderRadius: 16, paddingHorizontal: 14, justifyContent: 'center', borderWidth: 1, borderColor: 'rgba(25,56,130,0.18)' }}>
          <Text style={{ fontFamily: fonts.sansBold, fontSize: 14, color: colors.ink }}>Undo</Text>
        </Press>
      )}
    </Animated.View>
  );
}

/** Talking inside a note: white comes up from the bottom, with the words large on it. */
export function NoteHeard({ on }: { on: boolean }) {
  const live = useStore((s) => s.live);
  const v = useRef(new Animated.Value(0)).current;
  useEffect(() => { Animated.timing(v, { toValue: on ? 1 : 0, duration: on ? 280 : 200, easing: Easing.out(Easing.quad), useNativeDriver: true }).start(); }, [on]);
  const words = on ? live.split(/\s+/).filter(Boolean) : [];
  const from = Math.max(0, words.length - 30);
  return (
    <Animated.View pointerEvents="none" importantForAccessibility={on ? 'auto' : 'no-hide-descendants'} style={{ position: 'absolute', left: 0, right: 0, bottom: 0, paddingTop: 70, paddingBottom: BOTTOM + 96, paddingHorizontal: 24, opacity: v, transform: [{ translateY: v.interpolate({ inputRange: [0, 1], outputRange: [calm ? 0 : 24, 0] }) }] }}>
      <LinearGradient colors={['rgba(255,255,255,0)', 'rgba(255,255,255,0.95)', '#FFFFFF']} locations={[0, 0.32, 1]} style={StyleSheet.absoluteFill} />
      <View accessible accessibilityLiveRegion="polite" accessibilityLabel={words.join(' ') || 'Listening'} style={{ flexDirection: 'row', flexWrap: 'wrap', columnGap: 7, minHeight: 33 }}>
        {words.slice(from).map((w, i) => <Word key={from + i} text={w} size={27} line={33} />)}
        {on && <Cursor on size={27} line={33} />}
      </View>
    </Animated.View>
  );
}
