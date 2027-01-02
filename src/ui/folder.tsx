import React, { useEffect, useRef } from 'react';
import { Animated, StyleSheet, Text, View } from 'react-native';
import Svg, { Defs, Ellipse, LinearGradient as SvgGradient, Path, RadialGradient, Rect, Stop } from 'react-native-svg';
import { colors, fonts } from './theme';
import { calm } from './parts';

export type FolderPage = { title: string; words: string };

/**
 * His folder: a blue back with a tab, three pages standing out of it at slightly different angles, and a frosted front with the
 * count on it. Under a finger the front tips open and the pages rise. Measures are hundredths of its width, as on board 9.
 */
export function FolderGlyph({ pages, count, size = 104, open = false }: { pages: FolderPage[]; count: number; size?: number; open?: boolean }) {
  const u = size / 100;
  const v = useRef(new Animated.Value(open ? 1 : 0)).current;
  useEffect(() => { if (calm) v.setValue(open ? 1 : 0); else Animated.spring(v, { toValue: open ? 1 : 0, tension: 220, friction: 16, useNativeDriver: true }).start(); }, [open]);
  const x = [12, 33.5, 55], y = [19, 11, 18], turn = ['-9deg', '1.5deg', '10deg'], rise = [5, 7.5, 5];
  return (
    <View importantForAccessibility="no-hide-descendants" style={{ width: size, height: size }}>
      <Svg width={size} height={size} viewBox="0 0 100 100" style={StyleSheet.absoluteFill}>
        <Defs><RadialGradient id="sh" cx="50%" cy="50%" rx="50%" ry="50%"><Stop offset="0.3" stopColor={colors.ink} stopOpacity={0.26} /><Stop offset="1" stopColor={colors.ink} stopOpacity={0} /></RadialGradient></Defs>
        <Ellipse cx="50" cy="94" rx="47" ry="6" fill="url(#sh)" />
        <Path d="M3,30 a9 9 0 0 1 9,-9 h19 c4 0 6.2 1.3 8.4 3.9 l2.6 3.1 c2.2 2.6 4.4 3.9 8.4 3.9 h37.6 a9 9 0 0 1 9 9 v45.1 a9 9 0 0 1 -9 9 h-76 a9 9 0 0 1 -9 -9 z" fill={colors.ink} />
      </Svg>
      {pages.slice(0, 3).map((p, i) => (
        <Animated.View key={i} style={{ position: 'absolute', left: x[i] * u, top: y[i] * u, width: 33 * u, height: 46 * u, borderRadius: 3.4 * u, backgroundColor: '#FFFFFF', paddingHorizontal: 3.4 * u, paddingTop: 3.2 * u, overflow: 'hidden', borderWidth: StyleSheet.hairlineWidth, borderColor: 'rgba(25,56,130,0.35)', transformOrigin: ['50%', '100%', 0], transform: [{ translateY: v.interpolate({ inputRange: [0, 1], outputRange: [0, -rise[i] * u] }) }, { rotate: turn[i] }] }}>
          <Text allowFontScaling={false} numberOfLines={1} style={{ fontFamily: fonts.sansBold, fontSize: 4.6 * u, lineHeight: 5.8 * u, color: colors.ink, marginBottom: 1.4 * u }}>{p.title}</Text>
          <Text allowFontScaling={false} numberOfLines={7} style={{ fontFamily: fonts.sans, fontSize: 4 * u, lineHeight: 5.6 * u, color: colors.inkSoft }}>{p.words}</Text>
        </Animated.View>
      ))}
      <Animated.View style={{ position: 'absolute', left: 3 * u, width: 94 * u, top: 44 * u, height: 50 * u, borderRadius: 10.5 * u, overflow: 'hidden', borderWidth: 1, borderColor: 'rgba(255,255,255,0.6)', transformOrigin: ['50%', '100%', 0], transform: [{ perspective: 260 * u }, { rotateX: v.interpolate({ inputRange: [0, 1], outputRange: ['-18deg', '-38deg'] }) }] }}>
        <Svg width="100%" height="100%" style={StyleSheet.absoluteFill}>
          <Defs><SvgGradient id="fr" x1="0" y1="0" x2="0.35" y2="1"><Stop offset="0" stopColor="#E4E9F5" stopOpacity={0.92} /><Stop offset="0.45" stopColor="#AEBBDB" stopOpacity={0.84} /><Stop offset="1" stopColor="#7489BE" stopOpacity={0.84} /></SvgGradient></Defs>
          <Rect width="100%" height="100%" fill="url(#fr)" />
        </Svg>
        {count > 0 && <View style={{ position: 'absolute', right: 6 * u, bottom: 6 * u, minWidth: 19, height: 19, borderRadius: 10, paddingHorizontal: 5, backgroundColor: colors.paper, alignItems: 'center', justifyContent: 'center' }}>
          <Text allowFontScaling={false} style={{ fontFamily: fonts.sansBold, fontSize: 11, lineHeight: 14, color: colors.ink }}>{count}</Text>
        </View>}
      </Animated.View>
    </View>
  );
}
