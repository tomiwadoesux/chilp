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
 * What is written on a stack's front page. The lines step over the band: one that would touch it starts just under it
 * instead, and may take more than one row there. Only whole rows are shown, so nothing is ever cut in half.
 */
function FrontLines({ lines, left, top, bottom, band, gap, size, pitch, width, color }: { lines: string[]; left: number; top: number; bottom: number; band: [number, number]; gap: number; size: number; pitch: number; width: number; color: string }) {
  const above = Math.max(0, Math.floor((band[0] - top) / pitch));
  const under = Math.max(top, band[1] + gap);
  const rows = Math.max(0, Math.floor((bottom - under) / pitch));
  const line = (l: string, i: number, most = 1) => (
    <Text key={i} allowFontScaling={false} numberOfLines={most} style={{ fontFamily: fonts.sans, fontSize: size, lineHeight: pitch, color, includeFontPadding: false }}>{l}</Text>
  );
  return (
    <>
      <View style={{ position: 'absolute', left, top, width }}>{lines.slice(0, above).map((l, i) => line(l, i))}</View>
      {rows > 0 && <View style={{ position: 'absolute', left, top: under, width, height: rows * pitch, overflow: 'hidden' }}>{lines.slice(above, above + rows).map((l, i) => line(l, i, i === 0 ? rows : 1))}</View>}
    </>
  );
}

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
      {!selected && (
        <>
          <Text allowFontScaling={false} numberOfLines={1} style={{ position: 'absolute', left: 40 * u, top: 21 * u, width: 80 * u, fontFamily: fonts.serifBold, fontSize: 12 * u, lineHeight: 14 * u, color: colors.ink, includeFontPadding: false }}>{title}</Text>
          <FrontLines lines={lines.length ? lines : empty ? [empty] : []} left={40 * u} top={40 * u} bottom={135 * u} band={[(by - 12) * u, (by + 14) * u]} gap={4 * u} size={8 * u} pitch={11 * u} width={80 * u} color={colors.inkSoft} />
        </>
      )}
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

const SMALL: Record<number, number> = {
  56: require('../../assets/stack/small-56.png'), 76: require('../../assets/stack/small-76.png'), 96: require('../../assets/stack/small-96.png'),
  116: require('../../assets/stack/small-116.png'), 128: require('../../assets/stack/small-128.png'),
};
const SMALL_BAND = require('../../assets/stack/small-band.png');
/** Where the band lies on the small drawing, for each of the five places on the large one. */
const SMALL_TOP: Record<number, number> = { 56: 36, 76: 53, 96: 69, 116: 86, 128: 96 };

/**
 * The same closed stack drawn for a 132pt tile, so three fit across a phone. It is its own drawing, not the large one
 * made smaller, so every dither pixel is still one point. Selected, the front page turns blue and the count becomes a tick.
 */
export function SmallStack({ title, lines, count, band, selected }: { title: string; lines: string[]; count: number; band: number; selected?: boolean }) {
  const by = SMALL[band] ? band : 96;
  const y = SMALL_TOP[by];
  return (
    // The last five points of the drawing hold only a few dots of shadow; the name may come up under them.
    <View style={{ width: 132, height: 127 }}>
      <Image source={SMALL[by]} fadeDuration={0} resizeMode="stretch" style={{ position: 'absolute', left: 0, top: 0, width: 132, height: 132 }} />
      {selected && <View style={{ position: 'absolute', left: 27, top: 13, width: 78, height: 103, borderRadius: 2, backgroundColor: colors.ink }} />}
      <Text allowFontScaling={false} numberOfLines={1} style={{ position: 'absolute', left: 32, top: 17, width: 68, fontFamily: fonts.serifBold, fontSize: 10.5, lineHeight: 12, color: selected ? colors.paper : colors.ink, includeFontPadding: false }}>{title}</Text>
      <FrontLines lines={lines} left={32} top={32} bottom={113} band={[y, y + 20]} gap={3} size={7} pitch={9.5} width={68} color={selected ? 'rgba(244,241,234,0.78)' : colors.inkSoft} />
      <View style={{ position: 'absolute', left: 20, top: selected ? y - 2 : y, width: 92, height: selected ? 24 : 20, backgroundColor: colors.paper }} />
      <Image source={SMALL_BAND} fadeDuration={0} resizeMode="stretch" style={{ position: 'absolute', left: 20, top: y, width: 92, height: 20 }} />
      {selected ? (
        <View style={{ position: 'absolute', right: 23, top: y + 2, width: 16, height: 16, backgroundColor: colors.paper, alignItems: 'center', justifyContent: 'center' }}>
          <Svg width={12} height={12} viewBox="0 0 24 24"><Path d="M5 12.5l4.5 4.5L19 7.5" stroke={colors.ink} strokeWidth={3.4} strokeLinecap="round" strokeLinejoin="round" fill="none" /></Svg>
        </View>
      ) : (
        <View style={{ position: 'absolute', right: 25, top: y + 4, minWidth: 12, height: 12, paddingHorizontal: 2, backgroundColor: colors.paper, alignItems: 'center', justifyContent: 'center' }}>
          <Text allowFontScaling={false} style={{ fontFamily: fonts.sansBold, fontSize: 9, lineHeight: 12, color: colors.ink, includeFontPadding: false }}>{count}</Text>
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
