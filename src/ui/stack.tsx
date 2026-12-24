import React, { useEffect, useState } from 'react';
import { Image, Text, View } from 'react-native';
import Svg, { Path } from 'react-native-svg';
import { colors, fonts } from './theme';

// The dithered banded stack. The drawings are 160 by 160 points; these files are the same
// pictures enlarged five times with hard pixels, so the dither stays crisp on any screen.
const PAGES: Record<number, number> = {
  56: require('../../assets/stack/pages-56.png'), 76: require('../../assets/stack/pages-76.png'), 96: require('../../assets/stack/pages-96.png'),
  116: require('../../assets/stack/pages-116.png'), 128: require('../../assets/stack/pages-128.png'),
};
const BANDS: Record<number, number> = {
  56: require('../../assets/stack/band-56.png'), 76: require('../../assets/stack/band-76.png'), 96: require('../../assets/stack/band-96.png'),
  116: require('../../assets/stack/band-116.png'), 128: require('../../assets/stack/band-128.png'),
};
const SPRITE = require('../../assets/stack/sprite.png');

/**
 * A folder as a banded stack of pages, in three layers: the blank pages, the newest note's
 * title and lines written on the front page, then the band with the count in a small square box.
 */
export function Stack({ title, lines, count, band = 96, size = 160, empty, selected }: { title: string; lines: string[]; count?: number; band?: number; size?: number; empty?: string; selected?: boolean }) {
  const u = size / 160;
  const by = PAGES[band] ? band : 96;
  return (
    <View style={{ width: size, height: size }}>
      <Image source={PAGES[by]} fadeDuration={0} resizeMode="stretch" style={{ position: 'absolute', left: 0, top: 0, width: size, height: size }} />
      {selected && (
        // Selected in edit mode: the writing gives way to a plain light page with a tick.
        <View style={{ position: 'absolute', left: 34 * u, top: 16 * u, width: 92 * u, height: 124 * u, backgroundColor: colors.paper, alignItems: 'center', paddingTop: ((by > 90 ? (4 + by - 12) / 2 : (by + 12 + 128) / 2) - 16 - 17) * u }}>
          <Svg width={34 * u} height={34 * u} viewBox="0 0 24 24"><Path d="M5 12.5l4.5 4.5L19 7.5" stroke={colors.ink} strokeWidth={2.6} strokeLinecap="round" strokeLinejoin="round" fill="none" /></Svg>
        </View>
      )}
      <View style={{ position: 'absolute', left: 40 * u, top: 21 * u, width: 80 * u, height: 114 * u, overflow: 'hidden', opacity: selected ? 0 : 1 }}>
        <Text numberOfLines={1} style={{ fontFamily: fonts.serifBold, fontSize: 12 * u, lineHeight: 14 * u, color: colors.ink, marginBottom: 5 * u }}>{title}</Text>
        {(lines.length ? lines : empty ? [empty] : []).slice(0, 8).map((l, i) => (
          <Text key={i} numberOfLines={1} style={{ fontFamily: fonts.sans, fontSize: 8 * u, lineHeight: 11 * u, color: colors.inkSoft }}>{l}</Text>
        ))}
      </View>
      <View style={{ position: 'absolute', left: 24 * u, top: (by - 12) * u, width: 112 * u, height: 24 * u, backgroundColor: colors.paper }} />
      <Image source={BANDS[by]} fadeDuration={0} resizeMode="stretch" style={{ position: 'absolute', left: 0, top: 0, width: size, height: size }} />
      {count !== undefined && (
        <View style={{ position: 'absolute', right: 30 * u, top: (by - 6) * u, minWidth: 12 * u, height: 12 * u, paddingHorizontal: 3 * u, backgroundColor: colors.paper, alignItems: 'center', justifyContent: 'center' }}>
          <Text style={{ fontFamily: fonts.sansBold, fontSize: 8 * u, lineHeight: 11 * u, color: colors.ink, includeFontPadding: false }}>{count}</Text>
        </View>
      )}
    </View>
  );
}

/** The stack opening on the folder page: five frames, played once in under half a second. */
export function StackSprite({ height = 64 }: { height?: number }) {
  const w = (height * 54) / 64;
  const [frame, setFrame] = useState(0);
  useEffect(() => {
    let f = 0;
    let t: ReturnType<typeof setTimeout>;
    const step = () => { f += 1; setFrame(f); if (f < 4) t = setTimeout(step, 112); };
    t = setTimeout(step, 220);
    return () => clearTimeout(t);
  }, []);
  return (
    <View accessibilityLabel="Stack of notes" style={{ width: w, height, overflow: 'hidden' }}>
      <Image source={SPRITE} fadeDuration={0} resizeMode="stretch" style={{ position: 'absolute', top: 0, left: -w * frame, width: w * 5, height }} />
    </View>
  );
}
