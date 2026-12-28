import { Animated } from 'react-native';

/** How loud the voice is now, from 0 to 1. The red line beside the words moves with it. */
export const level = new Animated.Value(0);
let last = 0;

export function hearLevel(pcm: Int16Array) {
  let sum = 0;
  for (let i = 0; i < pcm.length; i += 4) { const v = pcm[i] / 32768; sum += v * v; }
  const rms = Math.sqrt(sum / Math.max(1, pcm.length / 4));
  const loud = Math.min(1, Math.max(0, (20 * Math.log10(Math.max(rms, 0.00001)) + 50) / 36));
  last = Math.max(loud, last * 0.55);
  Animated.timing(level, { toValue: last, duration: 100, useNativeDriver: true }).start();
}
