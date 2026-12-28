import React from 'react';
import type { ViewProps } from 'react-native';
import { View } from 'react-native';
import { requireNativeView, requireOptionalNativeModule } from 'expo';

/** The parts that Android draws itself, in modules/xchilp-bloom. */
const native = requireOptionalNativeModule<{ thud: () => boolean }>('XchilpBloom');

type BloomProps = ViewProps & { state: string; centerX: number; centerY: number; calm: boolean; jump: boolean };
type SoftProps = ViewProps & { /** How much of the top, and of the right side, is soft. */ edgeTop?: number; hold?: number; edgeRight?: number; follow?: string; /** Tell when the page is pulled down past its top. */ pull?: boolean; onPull?: (e: { nativeEvent: { dx: number; dy: number; vy: number; end: boolean } }) => void };
type SlideProps = ViewProps & { rest: number; calm: boolean };

/** The circle of blur and white that grows out of the New note button. */
export const Bloom: React.ComponentType<BloomProps> = native ? requireNativeView<BloomProps>('XchilpBloom') : (View as any);

/** The New folder stack: its band slides down three times and stops. */
export const Slide: React.ComponentType<SlideProps> = native ? requireNativeView<SlideProps>('XchilpSlide') : (View as any);

const softModule = requireOptionalNativeModule<{ live: boolean }>('XchilpSoft');
/** True when this phone can blur a page while it moves (Android 13 and later). */
export const softLive = !!softModule?.live;
export const pullLive = !!softModule;
/** Holds a page and softens its edges as it scrolls. On older phones it does nothing. */
export const Soft: React.ComponentType<SoftProps> = softModule ? requireNativeView<SoftProps>('XchilpSoft') : (View as any);

/** One short, firm tap in the hand: recording has begun. */
export function thud() {
  try { native?.thud(); } catch { /* a phone that refuses simply does not tap */ }
}
