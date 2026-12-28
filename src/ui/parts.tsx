import React, { useEffect, useRef } from 'react';
import { AccessibilityInfo, Animated, Dimensions, Easing, Pressable, StatusBar, StyleSheet, Text, View, type StyleProp, type ViewStyle, Keyboard } from 'react-native';
import Svg, { Circle, Path, Rect } from 'react-native-svg';
import { LinearGradient } from 'expo-linear-gradient';
import * as Haptics from 'expo-haptics';
import { colors, fonts } from './theme';
import { useStore, preview, shortWhen, type Note } from '../store';
import { initialWindowMetrics } from 'react-native-safe-area-context';

// The app draws edge to edge, so everything keeps clear of the status bar and the system navigation.
// The first reading can be missing or zero when the window is not attached yet, so App keeps these
// up to date from the live safe-area insets and redraws when they change.
const inset = initialWindowMetrics?.insets;
export let TOP = Math.max(inset?.top ?? 0, StatusBar.currentHeight ?? 0, 24) + 8;
export let BOTTOM = (inset?.bottom ?? 0) + 14;
export function setInsets(top: number, bottom: number) {
  TOP = Math.max(top, StatusBar.currentHeight ?? 0, 24) + 8;
  BOTTOM = bottom + 14;
}

// ---------- icons (drawn, so no icon font is needed)

type IconName = 'chevR' | 'chevL' | 'search' | 'mic' | 'gear' | 'folderPlus' | 'folder' | 'pin' | 'clock' | 'plus' | 'x' | 'undo' | 'sort' | 'check' | 'more' | 'list' | 'grid' | 'cloud' | 'phone' | 'pencil' | 'trash' | 'compose' | 'keyboard' | 'stop';

export function Icon({ name, size = 16, color = colors.ink, width = 2 }: { name: IconName; size?: number; color?: string; width?: number }) {
  const p = { stroke: color, strokeWidth: width, strokeLinecap: 'round' as const, strokeLinejoin: 'round' as const, fill: 'none' };
  return (
    <Svg width={size} height={size} viewBox="0 0 24 24">
      {name === 'chevR' && <Path d="M9 6l6 6-6 6" {...p} />}
      {name === 'chevL' && <Path d="M15 6l-6 6 6 6" {...p} />}
      {name === 'search' && <><Circle cx="11" cy="11" r="7" {...p} /><Path d="M20 20l-3.5-3.5" {...p} /></>}
      {name === 'mic' && <><Rect x="9" y="3" width="6" height="11" rx="3" {...p} /><Path d="M5 11a7 7 0 0 0 14 0M12 18v3" {...p} /></>}
      {name === 'gear' && <><Circle cx="12" cy="12" r="3" {...p} /><Path d="M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.5-1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z" {...p} /></>}
      {name === 'folder' && <Path d="M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z" {...p} />}
      {name === 'folderPlus' && <><Path d="M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z" {...p} /><Path d="M12 10.5v5M9.5 13h5" {...p} /></>}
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

/**
 * One page on top of the others. It slides in from the right when opened and back out when left.
 * The page under it stays alive, so going back finds it where it was, scroll and all.
 * `still`: the page is simply there, because the white it comes out of already covers the screen.
 */
export function Page({ children, leaving, covered, still, onIn, onGone }: { children: React.ReactNode; leaving: boolean; covered: boolean; still: boolean; onIn: () => void; onGone: () => void }) {
  const v = useRef(new Animated.Value(still ? 1 : 0)).current;
  useEffect(() => {
    if (leaving) Keyboard.dismiss();
    if (still && !leaving) { const t = setTimeout(onIn, 450); return () => clearTimeout(t); }
    Animated.timing(v, { toValue: leaving ? 0 : 1, duration: leaving ? 210 : 280, easing: leaving ? Easing.in(Easing.quad) : Easing.bezier(0.2, 0, 0, 1), useNativeDriver: true })
      .start(({ finished }) => { if (finished) (leaving ? onGone : onIn)(); });
  }, [leaving]);
  return (
    <Animated.View
      pointerEvents={leaving || covered ? 'none' : 'auto'}
      importantForAccessibility={leaving || covered ? 'no-hide-descendants' : 'auto'}
      style={[StyleSheet.absoluteFill, { backgroundColor: colors.paper, opacity: covered ? 0 : v.interpolate({ inputRange: [0, 0.6, 1], outputRange: [0, 1, 1] }), transform: [{ translateX: v.interpolate({ inputRange: [0, 1], outputRange: [calm ? 0 : 90, 0] }) }] }]}
    >
      {children}
    </Animated.View>
  );
}

// ---------- small pieces

export const frost: ViewStyle = { backgroundColor: 'rgba(255,255,255,0.6)', borderWidth: 1, borderColor: 'rgba(255,255,255,0.75)' };

export function ChipIcon({ name, onPress, label }: { name: IconName; onPress?: () => void; label: string }) {
  return (
    <Press onPress={onPress} label={label} scale={0.88} style={[frost, { width: 38, height: 38, borderRadius: 19, alignItems: 'center', justifyContent: 'center' }]}>
      <Icon name={name} size={17} width={1.9} />
    </Press>
  );
}

export function ChipText({ text, onPress, back }: { text: string; onPress?: () => void; back?: boolean }) {
  return (
    <Press onPress={onPress} label={text} style={[frost, { height: 38, borderRadius: 19, paddingLeft: back ? 9 : 14, paddingRight: 14, flexDirection: 'row', alignItems: 'center', gap: 4 }]}>
      {back && <Icon name="chevL" size={15} width={2.3} />}
      <Text style={{ fontFamily: fonts.sansBold, fontSize: 15, color: colors.ink }}>{text}</Text>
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
    <View style={{ minHeight: 36, flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', paddingLeft: 4 }}>
      <View style={{ flexDirection: 'row', alignItems: 'center', gap: 4 }}>
        <Icon name={icon} size={13} color={colors.inkSoft} />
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

/** A frosted card of slim note rows: title, one-line preview, day, chevron. */
export function NoteRows({ notes }: { notes: Note[] }) {
  const push = useStore((s) => s.push);
  const editing = useStore((s) => s.editing);
  const selected = useStore((s) => s.selected);
  return (
    <View style={[frost, { borderRadius: 20, overflow: 'hidden' }]}>
      {notes.map((n, i) => { const on = editing && selected.includes(n.id); return (
        <Pressable
          key={n.id}
          onPress={() => { if (editing) { void Haptics.selectionAsync(); useStore.getState().toggleSelected(n.id); } else push({ name: 'note', id: n.id }); }}
          android_ripple={{ color: 'rgba(25,56,130,0.08)' }}
          style={{ flexDirection: 'row', alignItems: 'center', gap: 10, paddingHorizontal: 16, paddingVertical: 5, minHeight: 48, borderBottomWidth: i < notes.length - 1 ? 1 : 0, borderColor: 'rgba(25,56,130,0.08)', backgroundColor: on ? colors.ink : 'transparent' }}
        >
          <View style={{ flex: 1, gap: 2 }}>
            <Text numberOfLines={1} style={{ fontFamily: fonts.sansBold, fontSize: 15, color: on ? colors.paper : colors.text }}>{n.title}</Text>
            <Text numberOfLines={1} style={{ fontFamily: fonts.sans, fontSize: 13, color: on ? 'rgba(244,241,234,0.75)' : colors.inkSoft }}>{preview(n)}</Text>
          </View>
          <Text style={{ fontFamily: fonts.sans, fontSize: 13, color: on ? 'rgba(244,241,234,0.75)' : colors.inkSoft }}>{shortWhen(n.updatedAt)}</Text>
          {on ? <Icon name="check" size={14} color={colors.paper} width={2.6} /> : <Icon name="chevR" size={13} color="#9A958B" width={2.3} />}
        </Pressable>
      ); })}
    </View>
  );
}

/** Soft fade so content that scrolls under the bottom bar dissolves into the paper. */
export function BottomFade({ height = 170 }: { height?: number }) {
  height += BOTTOM;
  return (
    <LinearGradient
      pointerEvents="none"
      colors={['rgba(244,241,234,0)', 'rgba(244,241,234,0.3)', 'rgba(244,241,234,0.75)', colors.paper]}
      locations={[0, 0.25, 0.42, 0.58]}
      style={{ position: 'absolute', left: 0, right: 0, bottom: 0, height }}
    />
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
  const set = useStore((s) => s.set);
  const composing = useStore((s) => s.compose !== 'idle');
  const live = phase === 'listening';
  // While talking the words land in the note itself, so the strip only speaks up afterwards.
  const visible = !composing && !live && (!!error || !!transcript || (!!noteId && phase !== 'idle'));
  useEffect(() => {
    if (phase !== 'idle' || (!transcript && !error)) return;
    const t = setTimeout(() => set({ transcript: '', lastNote: '', error: '' }), error ? 9000 : 6000);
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
        {!!meta && <Text numberOfLines={2} style={{ fontFamily: fonts.sans, fontSize: 11.5, color: colors.inkSoft, marginTop: 2 }}>{meta}</Text>}
      </View>
      {!!noteId && phase === 'idle' && !!transcript && !!timing && !error && (
        <Press onPress={() => { if (undo(noteId)) void Haptics.selectionAsync(); }} label="Undo" style={{ flexDirection: 'row', alignItems: 'center', gap: 4, paddingVertical: 2 }}>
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
