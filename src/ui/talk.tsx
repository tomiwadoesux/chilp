import React, { useEffect, useRef, useState } from 'react';
import { Animated, Easing, StyleSheet, Text, useWindowDimensions, View } from 'react-native';
import { LinearGradient } from 'expo-linear-gradient';
import * as Haptics from 'expo-haptics';
import { colors, fonts } from './theme';
import { useStore } from '../store';
import { SpokenLines } from './compose';
import { calm, Press } from './parts';

/** Talking inside a note: white comes up from the bottom, with the line being said in the middle of the screen. */
export function NoteHeard({ on }: { on: boolean }) {
  const live = useStore((s) => s.live);
  const tall = useWindowDimensions().height;
  const v = useRef(new Animated.Value(0)).current;
  useEffect(() => { Animated.timing(v, { toValue: on ? 1 : 0, duration: on ? 280 : 200, easing: Easing.out(Easing.quad), useNativeDriver: true }).start(); }, [on]);
  const words = on ? live.split(/\s+/).filter(Boolean) : [];
  return (
    <Animated.View pointerEvents="none" importantForAccessibility={on ? 'auto' : 'no-hide-descendants'} style={[StyleSheet.absoluteFill, { opacity: v }]}>
      <LinearGradient colors={['rgba(255,255,255,0)', 'rgba(255,255,255,0.94)', '#FFFFFF']} locations={[0.1, 0.36, 0.6]} style={StyleSheet.absoluteFill} />
      <View style={{ position: 'absolute', left: 24, right: 24, top: tall * 0.5 - 40 }}><SpokenLines words={words} listening={on} /></View>
    </Animated.View>
  );
}
