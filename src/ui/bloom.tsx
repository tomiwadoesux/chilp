import React from 'react';
import type { ViewProps } from 'react-native';
import { View } from 'react-native';
import { requireNativeView, requireOptionalNativeModule } from 'expo';

/** The parts that Android draws itself, in modules/xchilp-bloom. */
const native = requireOptionalNativeModule<{ thud: () => boolean }>('XchilpBloom');

type BloomProps = ViewProps & { state: string; centerX: number; centerY: number; calm: boolean; jump: boolean };
type SlideProps = ViewProps & { rest: number; calm: boolean };

/** The circle of blur and white that grows out of the New note button. */
export const Bloom: React.ComponentType<BloomProps> = native ? requireNativeView<BloomProps>('XchilpBloom') : (View as any);

/** The New folder stack: its band slides down three times and stops. Children are written on the front page. */
export const Slide: React.ComponentType<SlideProps> = native ? requireNativeView<SlideProps>('XchilpSlide') : (View as any);

/** One short, firm tap in the hand: recording has begun. */
export function thud() {
  try { native?.thud(); } catch { /* a phone that refuses simply does not tap */ }
}
