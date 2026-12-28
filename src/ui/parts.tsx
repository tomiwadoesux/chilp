import React, { createContext, useContext, useEffect, useRef, useState } from 'react';
import { AccessibilityInfo, Animated, Dimensions, Easing, Pressable, StatusBar, StyleSheet, Text, View, type StyleProp, type ViewStyle, Keyboard } from 'react-native';
import Svg, { Circle, Path, Rect } from 'react-native-svg';
import { LinearGradient } from 'expo-linear-gradient';
import { pullLive, Soft, softLive } from './bloom';
import * as Haptics from 'expo-haptics';
import { colors, fonts } from './theme';
import { useStore, type Route, type Spot } from '../store';
import { initialWindowMetrics } from 'react-native-safe-area-context';

// The app draws edge to edge, so everything keeps clear of the status bar and the system navigation.
// The first reading can be missing or zero when the window is not attached yet, so App keeps these
// up to date from the live safe-area insets and redraws when they change.
const inset = initialWindowMetrics?.insets;
/** The top buttons start exactly where the phone's own status bar ends, as Apple Notes does it. No gap of ours on top. */
export let TOP = Math.max(inset?.top ?? 0, StatusBar.currentHeight ?? 0, 24);
export let BOTTOM = (inset?.bottom ?? 0) + 14;
export function setInsets(top: number, bottom: number) {
  TOP = Math.max(top, StatusBar.currentHeight ?? 0, 24);
  BOTTOM = bottom + 14;
}

// ---------- icons (drawn, so no icon font is needed)

type IconName = 'chevR' | 'chevL' | 'search' | 'mic' | 'gear' | 'stackPlus' | 'stack' | 'pin' | 'clock' | 'plus' | 'x' | 'undo' | 'sort' | 'check' | 'more' | 'list' | 'grid' | 'cloud' | 'phone' | 'pencil' | 'trash' | 'compose' | 'keyboard' | 'stop' | 'up' | keyof typeof LINES;

/** Outline icons made of a single line each. */
const LINES = {
  globe: 'M12 3a9 9 0 1 0 0 18a9 9 0 0 0 0-18zM3 12h18M12 3c2.6 2.6 3.8 5.7 3.8 9s-1.2 6.4-3.8 9c-2.6-2.6-3.8-5.7-3.8-9s1.2-6.4 3.8-9z',
  talk: 'M12 3a9 9 0 1 0 0 18a9 9 0 0 0 0-18zM12 8.5a3.5 3.5 0 1 0 0 7a3.5 3.5 0 0 0 0-7z',
  say: 'M6.5 4h11A2.5 2.5 0 0 1 20 6.5v7a2.5 2.5 0 0 1-2.5 2.500H12l-4.500 4v-4h-1A2.500 2.500 0 0 1 4 13.500v-7A2.500 2.500 0 0 1 6.500 4zM8 8.500h8M8 12h5',
  lists: 'M4 7l1.500 1.500 3-3M4 14.500L5.500 16l3-3M12 7.500h8M12 15h8',
  size: 'M2.500 18.500l4.800-13 4.800 13M4.200 14h6.200M14.500 18.500l3.500-9 3.500 9M15.700 15.500h4.600',
  buzz: 'M8.500 4h7A1.500 1.500 0 0 1 17 5.500v13a1.500 1.500 0 0 1-1.500 1.500h-7A1.500 1.500 0 0 1 7 18.500v-13A1.500 1.500 0 0 1 8.500 4zM3.500 9.500v5M20.500 9.500v5',
  shield: 'M12 3l7.500 2.800v5.700c0 4.500-3 7.900-7.500 9.500c-4.500-1.600-7.500-5-7.500-9.500V5.800zM8.800 12l2.200 2.200 4.200-4.400',
  share: 'M12 15V3.500M7.500 7.500L12 3l4.500 4.500M5 12.500V19a1.500 1.500 0 0 0 1.500 1.500h11A1.500 1.500 0 0 0 19 19v-6.500',
  shelf: 'M3 19h18M6 19V6h4v13M10 19V9h3.500v10M14.500 19l2.200-11 3.300.7-2 10.300',
  help: 'M12 3a9 9 0 1 0 0 18a9 9 0 0 0 0-18zM9.500 9.600a2.600 2.600 0 1 1 3.800 2.300c-.9.500-1.300 1-1.300 1.900M12 16.800v.2',
} as const;

export function Icon({ name, size = 16, color = colors.ink, width = 2 }: { name: IconName; size?: number; color?: string; width?: number }) {
  const p = { stroke: color, strokeWidth: width, strokeLinecap: 'round' as const, strokeLinejoin: 'round' as const, fill: 'none' };
  return (
    <Svg width={size} height={size} viewBox="0 0 24 24">
      {name in LINES && <Path d={LINES[name as keyof typeof LINES]} {...p} />}
      {name === 'up' && <Path d="M12 19V5M6 11l6-6 6 6" {...p} />}
      {name === 'chevR' && <Path d="M9 6l6 6-6 6" {...p} />}
      {name === 'chevL' && <Path d="M15 6l-6 6 6 6" {...p} />}
      {name === 'search' && <><Circle cx="11" cy="11" r="7" {...p} /><Path d="M20 20l-3.5-3.5" {...p} /></>}
      {name === 'mic' && <><Rect x="9" y="3" width="6" height="11" rx="3" {...p} /><Path d="M5 11a7 7 0 0 0 14 0M12 18v3" {...p} /></>}
      {name === 'gear' && <><Circle cx="12" cy="12" r="3" {...p} /><Path d="M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.5-1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z" {...p} /></>}
      {/* A stack: a page with a thick band across it. */}
      {name === 'stack' && <><Rect x="6" y="3.5" width="12" height="17" rx="1.5" {...p} /><Path d="M3.5 13.5h17" {...p} strokeWidth={3.6} /></>}
      {name === 'stackPlus' && <><Rect x="4" y="3.5" width="11" height="17" rx="1.5" {...p} /><Path d="M2 13.5h15" {...p} strokeWidth={3.2} /><Path d="M20 3.5v6M17 6.5h6" {...p} /></>}
      {name === 'pin' && <><Path d="M9 3h6l-1 7 3 3H7l3-3z" {...p} /><Path d="M12 13v8" {...p} /></>}
      {name === 'clock' && <><Circle cx="12" cy="12" r="9" {...p} /><Path d="M12 7v5l3 2" {...p} /></>}
      {name === 'plus' && <Path d="M12 5v14M5 12h14" {...p} />}
      {name === 'x' && <Path d="M6 6l12 12M18 6L6 18" {...p} />}
      {name === 'undo' && <Path d="M9 14L4 9l5-5M4 9h10a6 6 0 0 1 0 12h-3" {...p} />}
      {name === 'sort' && <Path d="M7 4v16M7 4L4 7M7 4l3 3M17 20V4M17 20l-3-3M17 20l3-3" {...p} />}
      {name === 'check' && <Path d="M5 12.5l4.5 4.5L19 7.5" {...p} />}
      {name === 'more' && <><Circle cx="5" cy="12" r="1.6" fill={color} /><Circle cx="12" cy="12" r="1.6" fill={color} /><Circle cx="19" cy="12" r="1.6" fill={color} /></>}
      {name === 'list' && <Path d="M5 7h14M5 12h14M5 17h14" {...p} />}
      {name === 'grid' && <><Rect x="4" y="4" width="7" height="7" rx="1.5" {...p} /><Rect x="13" y="4" width="7" height="7" rx="1.5" {...p} /><Rect x="4" y="13" width="7" height="7" rx="1.5" {...p} /><Rect x="13" y="13" width="7" height="7" rx="1.5" {...p} /></>}
      {name === 'pencil' && <><Path d="M4 20l1-4L16.5 4.5a2.1 2.1 0 0 1 3 3L8 19z" {...p} /><Path d="M14.5 6.5l3 3" {...p} /></>}
      {name === 'compose' && <><Path d="M12 4H6a2 2 0 0 0-2 2v12a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-6" {...p} /><Path d="M18.4 3.6a2 2 0 0 1 2.9 2.9L12.5 15.3l-3.9 1 1-3.9z" {...p} /></>}
      {name === 'keyboard' && <><Rect x="3" y="4" width="18" height="11" rx="2" {...p} /><Path d="M7 8h.01M11 8h.01M15 8h.01M8 11.5h8M9 19l3 2.5 3-2.5" {...p} /></>}
      {name === 'stop' && <Rect x="7" y="7" width="10" height="10" rx="2.5" fill={color} />}
      {name === 'trash' && <><Path d="M4 7h16M10 3h4M6 7l1 13h10l1-13M10 11v6M14 11v6" {...p} /></>}
      {name === 'cloud' && <Path d="M7 18a4.5 4.5 0 0 1-.6-8.96A6 6 0 0 1 18 10.5 3.8 3.8 0 0 1 17.5 18z" {...p} />}
      {name === 'phone' && <><Rect x="7" y="2.5" width="10" height="19" rx="2.5" {...p} /><Path d="M11 18.5h2" {...p} /></>}
    </Svg>
  );
}

/** The Xchilp mark: four round nodes joined by three lines. */
export function Logo({ size = 34, color = colors.ink }: { size?: number; color?: string }) {
  return (
    <Svg width={size} height={size * 0.96} viewBox="0 0 100 96" accessibilityLabel="Xchilp logo">
      <Path d="M49.8 9.5V59.4M9.8 34L90 85M90 33.8L49.8 59.4" stroke={color} strokeWidth={5.2} strokeLinecap="round" fill="none" />
      <Circle cx="49.8" cy="9.5" r="9" fill={color} />
      <Circle cx="9.8" cy="34" r="9" fill={color} />
      <Circle cx="90" cy="33.8" r="9" fill={color} />
      <Circle cx="90" cy="85" r="9.4" fill={color} />
    </Svg>
  );
}

// ---------- motion

/** True when the phone asks for less motion: things then fade in place instead of moving. */
export let calm = false;
AccessibilityInfo.isReduceMotionEnabled().then((v) => { calm = v; }).catch(() => {});
AccessibilityInfo.addEventListener('reduceMotionChanged', (v) => { calm = v; });

/** Every tappable thing answers the finger at once: down is near instant, up springs back. */
export function Press({ onPress, children, style, outer, scale = 0.96, label, disabled }: { onPress?: () => void; children: React.ReactNode; style?: StyleProp<ViewStyle>; outer?: StyleProp<ViewStyle>; scale?: number; label?: string; disabled?: boolean }) {
  const v = useRef(new Animated.Value(0)).current;
  const down = () => Animated.timing(v, { toValue: 1, duration: 70, easing: Easing.out(Easing.quad), useNativeDriver: true }).start();
  // A quick tap still gets its full dip before it springs back.
  const up = () => Animated.sequence([Animated.timing(v, { toValue: 1, duration: 50, useNativeDriver: true }), Animated.spring(v, { toValue: 0, tension: 260, friction: 13, useNativeDriver: true })]).start();
  return (
    <Pressable onPress={onPress} onPressIn={down} onPressOut={up} disabled={disabled} accessibilityRole="button" accessibilityLabel={label} hitSlop={6} style={outer}>
      <Animated.View style={[style, { transform: [{ scale: v.interpolate({ inputRange: [0, 1], outputRange: [1, calm ? 1 : scale] }) }], opacity: v.interpolate({ inputRange: [0, 1], outputRange: [disabled ? 0.4 : 1, 0.8], extrapolate: 'clamp' }) }]}>
        {children}
      </Animated.View>
    </Pressable>
  );
}

/** Content that rises into place when a screen appears, one piece after another. */
export function Rise({ order = 0, still, far = 10, children, style }: { order?: number; still?: boolean; far?: number; children: React.ReactNode; style?: StyleProp<ViewStyle> }) {
  const v = useRef(new Animated.Value(still ? 1 : 0)).current;
  useEffect(() => {
    if (still) return;
    Animated.timing(v, { toValue: 1, duration: 320, delay: order * 45, easing: Easing.out(Easing.cubic), useNativeDriver: true }).start();
  }, []);
  return <Animated.View style={[style, { opacity: v, transform: [{ translateY: v.interpolate({ inputRange: [0, 1], outputRange: [calm ? 0 : far, 0] }) }] }]}>{children}</Animated.View>;
}

/** The size of the whole app on the screen, kept by App.tsx, and the view everything is measured against. */
export const stage: { w: number; h: number; root: React.ComponentRef<typeof View> | null } = { w: Dimensions.get('window').width, h: Dimensions.get('window').height, root: null };
/** Where something is on the screen now, for a page to grow out of. */
export function spotOf(v: React.ComponentRef<typeof View> | null, then: (s?: Spot) => void) {
  if (!v || !stage.root || calm) { then(); return; }
  stage.root.measureInWindow((rx, ry) => v.measureInWindow((x, y, w, h) => then(w > 0 && h > 0 ? { x: x - rx, y: y - ry, w, h } : undefined)));
}

export type Coming = 'grow' | 'slide' | 'still';
export const comingOf = (r: Route, fresh: string): Coming => (r.name === 'search' || (r.name === 'note' && r.id === fresh) ? 'still' : r.name === 'note' && r.from && !calm ? 'grow' : 'slide');

/** What a page may ask of the way it was opened: pull it down to close it, and whether it has arrived. */
export const PageWays = createContext<{ pull?: (e: { dx: number; dy: number; vy: number; end: boolean }) => void; arrived: boolean }>({ arrived: true });

const OUT = Easing.bezier(0.3, 0.78, 0.12, 1);
/** Corners while a page is on its way, in its own full size. Scaled down to a small page they are its six points. */
const ROUND = 26;

/**
 * One page on top of the others, driven by `v`: 0 is closed, 1 is in place. The page under it stays alive, so going back
 * finds it where it was, scroll and all.
 *  grow: a note comes out of its own small page and goes back into it. Pulling it down does the same under the finger.
 *  slide: from the right, across the whole screen.
 *  still: it is simply there, because the white it comes out of already covers the screen. It leaves to the right.
 */
export function Page({ children, v, way, from, leaving, covered, over, onIn, onLift, onGone, onClose }: { children: React.ReactNode; v: Animated.Value; way: Coming; from?: Spot; leaving: boolean; covered: boolean; /** Drawn above the page while it moves. */ over?: React.ReactNode; onIn: () => void; /** The page is off its place again: what is under it can be seen. */ onLift: () => void; onGone: () => void; onClose: () => void }) {
  const dx = useRef(new Animated.Value(0)).current, dy = useRef(new Animated.Value(0)).current;
  const [arrived, setArrived] = useState(way === 'still');
  const { w: W, h: H } = stage;
  const back = (to: number, ms: number) => Animated.parallel([
    Animated.timing(v, { toValue: to, duration: ms, easing: to || way === 'grow' ? OUT : Easing.bezier(0.3, 0, 0.4, 1), useNativeDriver: true }),
    Animated.timing(dx, { toValue: 0, duration: ms, easing: OUT, useNativeDriver: true }),
    Animated.timing(dy, { toValue: 0, duration: ms, easing: OUT, useNativeDriver: true }),
  ]);
  useEffect(() => {
    if (leaving) { Keyboard.dismiss(); setArrived(false); }
    if (way === 'still' && !leaving) { v.setValue(1); const t = setTimeout(onIn, 450); return () => clearTimeout(t); }
    back(leaving ? 0 : 1, calm ? 200 : leaving ? (way === 'grow' ? 420 : 300) : way === 'grow' ? 480 : 420).start(({ finished }) => {
      if (!finished) return;
      if (leaving) onGone(); else { setArrived(true); onIn(); }
    });
  }, [leaving]);
  const pull = way !== 'grow' || !from ? undefined : (e: { dx: number; dy: number; vy: number; end: boolean }) => {
    if (leaving) return;
    if (!e.end) {
      if (arrived) { setArrived(false); onLift(); }
      v.setValue(1 - 0.34 * Math.min(1, Math.max(0, e.dy) / 460)); dx.setValue(e.dx * 0.5); dy.setValue(Math.max(0, e.dy) * 0.32);
    } else if (e.dy > 120 || e.vy > 1100) { void Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light); onClose(); }
    else back(1, 300).start(({ finished }) => { if (finished) { setArrived(true); onIn(); } });
  };
  const ways = { pull, arrived };
  const hidden = { pointerEvents: (leaving || covered ? 'none' : 'auto') as 'none' | 'auto', importantForAccessibility: (leaving || covered ? 'no-hide-descendants' : 'auto') as 'auto' | 'no-hide-descendants' };

  if (way === 'grow' && from) {
    const s0 = from.w / W, cut = Math.max(0, H - from.h / s0);
    const to = (a: number, b: number) => v.interpolate({ inputRange: [0, 1], outputRange: [a, b] });
    const round = arrived ? 0 : ROUND;
    return (
      <View {...hidden} style={[StyleSheet.absoluteFill, { opacity: covered ? 0 : 1 }]}>
        <Animated.View pointerEvents="none" style={[StyleSheet.absoluteFill, { backgroundColor: colors.text, opacity: to(0, 0.2) }]} />
        <Animated.View style={{ position: 'absolute', left: 0, top: 0, width: W, height: H, opacity: v.interpolate({ inputRange: [0, 0.18], outputRange: [0, 1], extrapolate: 'clamp' }), transformOrigin: [0, 0, 0], transform: [{ translateX: Animated.add(to(from.x, 0), dx) }, { translateY: Animated.add(to(from.y, 0), dy) }, { scale: to(s0, 1) }] }}>
          {/* The bottom of the page is let down as it grows: one box holds it up, the one inside puts the words back. */}
          <Animated.View style={{ flex: 1, overflow: 'hidden', borderRadius: round, transform: [{ translateY: to(-cut, 0) }] }}>
            <Animated.View style={{ flex: 1, overflow: 'hidden', borderRadius: round, backgroundColor: colors.paper, transform: [{ translateY: to(cut, 0) }] }}>
              <PageWays.Provider value={ways}>{children}</PageWays.Provider>
            </Animated.View>
          </Animated.View>
        </Animated.View>
      </View>
    );
  }
  return (
    <View {...hidden} style={[StyleSheet.absoluteFill, { opacity: covered ? 0 : 1 }]}>
      <Animated.View pointerEvents="none" style={[StyleSheet.absoluteFill, { backgroundColor: colors.text, opacity: v.interpolate({ inputRange: [0, 1], outputRange: [0, 0.1] }) }]} />
      <Animated.View style={[StyleSheet.absoluteFill, { backgroundColor: colors.paper, opacity: calm ? v : 1, transform: [{ translateX: v.interpolate({ inputRange: [0, 1], outputRange: [calm ? 0 : W, 0] }) }] }]}>
        <PageWays.Provider value={ways}>{children}</PageWays.Provider>
      </Animated.View>
      {!arrived && over}
    </View>
  );
}

// ---------- small pieces

/** The buttons along the top: glass with a hairline edge and next to no shadow. */
export const topGlass: ViewStyle = { height: 36, borderRadius: 18, alignItems: 'center', justifyContent: 'center', backgroundColor: 'rgba(253,252,249,0.92)', borderWidth: StyleSheet.hairlineWidth, borderColor: 'rgba(22,24,29,0.12)' };

export const frost: ViewStyle = { backgroundColor: 'rgba(255,255,255,0.6)', borderWidth: 1, borderColor: 'rgba(255,255,255,0.75)' };

export function ChipIcon({ name, onPress, label }: { name: IconName; onPress?: () => void; label: string }) {
  return (
    <Press onPress={onPress} label={label} scale={0.88} style={[topGlass, { width: 36 }]}>
      <Icon name={name} size={17} width={1.9} />
    </Press>
  );
}

/** Back is a round button with only the arrow. */
export function BackChip({ onPress }: { onPress?: () => void }) {
  return <ChipIcon name="chevL" label="Back" onPress={onPress} />;
}

export function TopBar({ left, right }: { left?: React.ReactNode; right?: React.ReactNode }) {
  return (
    <View pointerEvents="box-none" style={{ position: 'absolute', top: TOP, left: 16, right: 16, flexDirection: 'row', alignItems: 'flex-start', justifyContent: 'space-between' }}>
      <View style={{ flexDirection: 'row', gap: 8 }}>{left}</View>
      <View style={{ flexDirection: 'row', alignItems: 'flex-start', gap: 8 }}>{right}</View>
    </View>
  );
}

export function SectionHeading({ icon, text, right }: { icon: IconName; text: string; right?: React.ReactNode }) {
  return (
    <View style={{ minHeight: 36, flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' }}>
      <View style={{ flexDirection: 'row', alignItems: 'center', gap: 4 }}>
        <Icon name={icon} size={14} color={colors.inkSoft} />
        <Text style={{ fontFamily: fonts.sans, fontSize: 13, color: colors.inkSoft }}>{text}</Text>
      </View>
      {right}
    </View>
  );
}

export function SeeAll({ onPress }: { onPress: () => void }) {
  return (
    <Press onPress={onPress} label="See all" style={{ flexDirection: 'row', alignItems: 'center', gap: 3, paddingHorizontal: 6, minHeight: 36 }}>
      <Text style={{ fontFamily: fonts.sansBold, fontSize: 13, color: colors.ink }}>See all</Text>
      <Icon name="chevR" size={12} width={2.4} />
    </Press>
  );
}

/** What scrolls under the bottom bar goes into the paper over a short stretch just above it. `solid`: from the bottom of the screen to just under the top of the bar. */
export function BottomFade({ solid = BOTTOM + 50 }: { solid?: number }) {
  return (
    <View pointerEvents="none" style={{ position: 'absolute', left: 0, right: 0, bottom: 0 }}>
      <LinearGradient colors={['rgba(244,241,234,0)', 'rgba(244,241,234,0.12)', 'rgba(244,241,234,0.4)', 'rgba(244,241,234,0.74)', 'rgba(244,241,234,0.94)', colors.paper]} locations={[0, 0.2, 0.42, 0.66, 0.86, 1]} style={{ height: 45 }} />
      <View style={{ height: solid, backgroundColor: colors.paper }} />
    </View>
  );
}

/** An older phone: only the strip behind the clock goes pale, where nothing lies at rest. */
const PaleTop = () => <LinearGradient pointerEvents="none" colors={['rgba(244,241,234,0.96)', 'rgba(244,241,234,0.9)', 'rgba(244,241,234,0)']} locations={[0, 0.7, 1]} style={{ position: 'absolute', left: 0, right: 0, top: 0, height: TOP + 6 }} />;

/** A scrolling page whose top goes blurry and pale behind the clock and the top buttons once it moves. */
export function SoftTop({ children, height = 69, hold }: { children: React.ReactNode; height?: number; hold?: number }) {
  const { pull } = useContext(PageWays);
  if (pullLive) return (
    <Soft edgeTop={softLive ? TOP + height : 0} hold={hold ?? 0.3} pull={!!pull} onPull={pull ? (e) => pull(e.nativeEvent) : undefined} style={{ flex: 1 }}>
      {children}
      {!softLive && <PaleTop />}
    </Soft>
  );
  return (
    <View style={{ flex: 1 }}>
      {children}
      <PaleTop />
    </View>
  );
}

/** The square box that is ticked when a note is selected. */
export function TickBox({ on, size = 22 }: { on: boolean; size?: number }) {
  return (
    <View style={{ width: size, height: size, borderRadius: size * 0.27, borderWidth: on ? 0 : 1.5, borderColor: '#C9C3B5', backgroundColor: on ? colors.ink : colors.card, alignItems: 'center', justifyContent: 'center' }}>
      {on && <Icon name="check" size={size * 0.64} width={3.4} color={colors.card} />}
    </View>
  );
}

// ---------- voice

/** What was heard, and what came of it. Red only while listening. */
export function TranscriptStrip({ noteId }: { noteId?: string }) {
  const phase = useStore((s) => s.phase);
  const transcript = useStore((s) => s.transcript);
  const note = useStore((s) => s.lastNote);
  const error = useStore((s) => s.error);
  const timing = useStore((s) => s.lastTiming);
  const undo = useStore((s) => s.undo);
  const change = useStore((s) => s.change);
  const set = useStore((s) => s.set);
  const composing = useStore((s) => s.compose !== 'idle');
  const live = phase === 'listening';
  // While talking the words land in the note itself, so the strip only speaks up afterwards.
  const visible = !composing && !live && (!!error || !!transcript || (!!noteId && phase !== 'idle'));
  useEffect(() => {
    if (phase !== 'idle' || (!transcript && !error)) return;
    // A question, or something that can be taken back, stays a little longer.
    const t = setTimeout(() => set({ transcript: '', lastNote: '', error: '', ...(noteId ? {} : { change: '' }) }), error || change || note.endsWith('?') ? 10000 : 6000);
    return () => clearTimeout(t);
  }, [phase, transcript, error]);
  const v = useRef(new Animated.Value(0)).current;
  useEffect(() => {
    Animated.spring(v, { toValue: visible ? 1 : 0, tension: 200, friction: 20, useNativeDriver: true }).start();
  }, [visible]);
  if (!visible) return null;
  const line = error ? error : phase !== 'idle' ? 'Writing' : `“${transcript}”`;
  const meta = error ? '' : note;
  return (
    <Animated.View style={{ marginHorizontal: 16, flexDirection: 'row', alignItems: 'flex-start', gap: 10, paddingHorizontal: 14, paddingVertical: 10, borderRadius: 18, backgroundColor: live ? 'rgba(217,72,43,0.10)' : 'rgba(255,255,255,0.72)', borderWidth: 1, borderColor: live ? 'rgba(217,72,43,0.25)' : 'rgba(255,255,255,0.8)', opacity: v, transform: [{ translateY: v.interpolate({ inputRange: [0, 1], outputRange: [10, 0] }) }] }}>
      {live && <View style={{ width: 7, height: 7, borderRadius: 4, backgroundColor: colors.live, marginTop: 7 }} />}
      <View style={{ flex: 1 }}>
        <Text numberOfLines={3} style={{ fontFamily: fonts.serif, fontSize: 16, lineHeight: 21, color: colors.text }}>{line}</Text>
        {!!meta && <Text numberOfLines={3} style={{ fontFamily: fonts.sans, fontSize: meta.endsWith('?') ? 15 : 13, lineHeight: meta.endsWith('?') ? 20 : 17, color: meta.endsWith('?') ? colors.text : colors.inkSoft, marginTop: 2 }}>{meta}</Text>}
      </View>
      {phase === 'idle' && !!transcript && !error && (noteId ? !!timing : !!change) && (
        <Press onPress={() => { if (undo(noteId ?? '')) void Haptics.selectionAsync(); }} label="Undo" style={{ flexDirection: 'row', alignItems: 'center', gap: 4, paddingVertical: 2 }}>
          <Icon name="undo" size={13} width={2.2} />
          <Text style={{ fontFamily: fonts.sansBold, fontSize: 13, color: colors.ink }}>Undo</Text>
        </Press>
      )}
    </Animated.View>
  );
}

/** Height of the on-screen keyboard, so bars at the bottom can sit on top of it. */
export function useKeyboard(): number {
  const [h, setH] = React.useState(0);
  React.useEffect(() => {
    // Measured from the bottom of the whole screen: the reported height alone leaves out the system navigation bar.
    const a = Keyboard.addListener('keyboardDidShow', (e) => {
      const c = e.endCoordinates;
      const fromTop = c?.screenY ? Dimensions.get('screen').height - c.screenY : 0;
      setH(Math.max(c?.height ?? 0, fromTop));
    });
    const b = Keyboard.addListener('keyboardDidHide', () => setH(0));
    return () => { a.remove(); b.remove(); };
  }, []);
  return h;
}
