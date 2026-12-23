import { Platform } from 'react-native';

/** Paper and ink. The phone app should already feel like the e-ink device. */
export const colors = {
  paper: '#F4F1EA',
  ink: '#161616',
  inkSoft: '#6B675F',
  rule: '#D9D4C8',
  done: '#A39E93',
  accent: '#161616',
};

export const fonts = {
  serif: Platform.select({ ios: 'Georgia', android: 'serif', default: 'serif' }),
  sans: Platform.select({ ios: 'System', android: 'sans-serif', default: 'sans-serif' }),
  mono: Platform.select({ ios: 'Menlo', android: 'monospace', default: 'monospace' }),
};
