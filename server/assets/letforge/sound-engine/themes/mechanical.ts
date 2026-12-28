import type { SoundId } from '../catalog';
import type { Layer, NoiseLayer, Recipe } from '../types';

// Mechanical: タイプライター・錠前・歯車。硬い部品が当たる音と、小さなベル。A メジャー。

const A4 = 440;
const E5 = 659.26;
const A5 = 880;
const B5 = 987.77;
const C6 = 1046.5;
const CS6 = 1108.73;
const E6 = 1318.51;
const A6 = 1760;

/** 金属や樹脂の部品が当たる音。`size` が大きいほど低く重い */
const clack = (size: number, at: number, gain: number, decay = 0.022): Layer[] => [
  { wave: 'noise', at, gain, decay, filter: { type: 'bandpass', freq: 3400 / size, q: 2.2 } },
  { wave: 'triangle', freq: 980 / size, freqEnd: 860 / size, at, gain: gain * 0.5, decay: decay * 1.8 },
  { wave: 'sine', freq: 2350 / size, at, gain: gain * 0.18, decay: decay * 1.2 },
];

/** 小さなベル（1 : 2.76 : 5.4） */
const bell = (freq: number, at: number, gain: number, decay: number): Layer[] => [
  { wave: 'sine', freq, at, gain, decay },
  { wave: 'sine', freq: freq * 2.76, at, gain: gain * 0.24, decay: decay * 0.5 },
  { wave: 'sine', freq: freq * 5.4, at, gain: gain * 0.06, decay: decay * 0.2 },
];

/** 歯車が `count` 枚ぶん送られる音。`from` から `to` へ重さが変わる */
const ratchet = (count: number, step: number, from: number, to: number, gain: number, at = 0): Layer[] =>
  Array.from({ length: count }, (_, i) => clack(from + ((to - from) * i) / Math.max(1, count - 1), at + i * step, gain, 0.012)).flat();

/** 紙送りやレールの滑り */
const slide = (from: number, to: number, gain: number, attack: number, decay: number, at = 0): NoiseLayer => ({
  wave: 'noise',
  at,
  gain,
  attack,
  decay,
  filter: { type: 'bandpass', freq: from, freqEnd: to, q: 1.6 },
});

export const mechanical: Record<SoundId, Recipe> = {
  buttonPrimary: { cutoff: 7500, layers: [...clack(1.3, 0, 0.5, 0.026), ...clack(0.95, 0.045, 0.2, 0.014)] },
  buttonSecondary: { cutoff: 6500, layers: clack(1.5, 0, 0.5, 0.024) },
  softTap: { cutoff: 3800, jitter: 0.03, layers: clack(1.8, 0, 0.45, 0.02) },
  mechKey: { cutoff: 9000, jitter: 0.04, layers: [...clack(1, 0, 0.5, 0.016), ...clack(1.7, 0.012, 0.4, 0.024), ...clack(0.9, 0.06, 0.2, 0.012)] },

  toggleOn: { cutoff: 8000, layers: [...clack(1.6, 0, 0.36, 0.018), ...clack(0.95, 0.045, 0.5, 0.022)] },
  toggleOff: { cutoff: 6500, layers: [...clack(0.95, 0, 0.36, 0.018), ...clack(1.6, 0.045, 0.5, 0.024)] },
  checkboxOn: { cutoff: 8500, layers: [...clack(1.1, 0, 0.45, 0.016), ...bell(CS6, 0.018, 0.14, 0.08)] },
  checkboxOff: { cutoff: 6500, layers: clack(1.35, 0, 0.48, 0.02) },
  tabSwitch: { cutoff: 7500, layers: [...clack(1.2, 0, 0.42, 0.015), ...clack(1, 0.03, 0.34, 0.015)] },

  success: { cutoff: 8000, layers: [...clack(1.2, 0, 0.3, 0.018), ...bell(A5, 0.02, 0.32, 0.22), ...bell(E6, 0.11, 0.4, 0.42)] },
  complete: {
    cutoff: 8500,
    layers: [
      ...ratchet(4, 0.055, 1.6, 1, 0.24),
      ...bell(A5, 0.22, 0.34, 0.6),
      ...bell(CS6, 0.3, 0.32, 0.6),
      ...bell(E6, 0.38, 0.36, 0.9),
      ...bell(A4, 0.38, 0.24, 0.8),
    ],
  },
  warning: { cutoff: 6500, layers: [...clack(1.3, 0, 0.26), ...bell(B5, 0, 0.36, 0.14), ...clack(1.3, 0.16, 0.26), ...bell(B5, 0.16, 0.36, 0.24)] },
  error: { cutoff: 3000, layers: [...clack(2.4, 0, 0.5, 0.05), ...clack(3, 0.12, 0.6, 0.08), { wave: 'triangle', freq: 233.08, at: 0.12, gain: 0.3, decay: 0.24 }] },

  message: { cutoff: 7500, layers: [...bell(E6, 0, 0.36, 0.16), ...bell(CS6, 0.1, 0.38, 0.34)] },
  mention: { cutoff: 8000, layers: [...clack(1, 0, 0.16, 0.012), ...bell(A6, 0, 0.36, 0.18), ...bell(E6, 0.09, 0.4, 0.42)] },
  reminder: {
    cutoff: 7000,
    layers: [0, 0.075, 0.15, 0.225, 0.52, 0.595, 0.67, 0.745].flatMap((at, i) => bell(i % 2 ? E6 : CS6, at, i < 4 ? 0.34 : 0.27, i % 4 === 3 ? 0.36 : 0.1)),
  },
  badge: { cutoff: 7500, layers: bell(E6, 0, 0.4, 0.18) },

  popupOpen: { cutoff: 7500, layers: [slide(900, 3000, 0.3, 0.025, 0.06), ...clack(1.1, 0.07, 0.42, 0.02)] },
  popupClose: { cutoff: 6000, layers: [slide(2800, 900, 0.3, 0.01, 0.07), ...clack(1.6, 0.07, 0.46, 0.024)] },
  drawerOpen: { cutoff: 6500, layers: [...clack(1.5, 0, 0.2, 0.014), slide(600, 2400, 0.4, 0.07, 0.12, 0.01), ...clack(1.2, 0.17, 0.3, 0.018)] },
  drawerClose: { cutoff: 5000, layers: [slide(2200, 520, 0.4, 0.03, 0.13), ...clack(2.1, 0.15, 0.55, 0.035)] },
  swipe: { cutoff: 7000, layers: ratchet(5, 0.024, 1.5, 0.95, 0.4) },

  pickup: { cutoff: 7000, layers: [...clack(1.4, 0, 0.36, 0.014), slide(1200, 2600, 0.24, 0.02, 0.04, 0.01)] },
  drop: { cutoff: 4000, layers: clack(2.3, 0, 0.6, 0.05) },
  snap: { cutoff: 9000, layers: [...clack(0.9, 0, 0.5, 0.012), ...clack(1.25, 0.02, 0.4, 0.018)] },
  trash: { cutoff: 5500, layers: [slide(2800, 700, 0.42, 0.012, 0.12), ...clack(2, 0.1, 0.45, 0.04), ...clack(2.6, 0.18, 0.4, 0.05)] },

  hover: { cutoff: 5500, jitter: 0.03, layers: clack(1.1, 0, 0.4, 0.01) },
  typing: { cutoff: 7500, jitter: 0.07, layers: [...clack(1.2, 0, 0.42, 0.014), ...clack(1.8, 0.008, 0.25, 0.018)] },
  copy: { cutoff: 7500, layers: [...clack(1.2, 0, 0.42, 0.015), ...clack(1, 0.08, 0.46, 0.018)] },
  loaded: { cutoff: 7500, layers: [...ratchet(3, 0.05, 1.5, 1.1, 0.22), ...bell(A5, 0.15, 0.36, 0.26), ...bell(CS6, 0.24, 0.38, 0.45)] },
  undo: { cutoff: 6000, layers: ratchet(3, 0.04, 1, 1.7, 0.46) },

  select: { cutoff: 8500, layers: [...clack(1.05, 0, 0.5, 0.014), ...clack(1.4, 0.014, 0.25, 0.02)] },
  increase: { cutoff: 7500, jitter: 0.015, layers: [...clack(1.35, 0, 0.3, 0.01), ...clack(1, 0.022, 0.42, 0.014)] },
  decrease: { cutoff: 6500, jitter: 0.015, layers: [...clack(1, 0, 0.3, 0.01), ...clack(1.45, 0.022, 0.42, 0.016)] },
  limit: { cutoff: 3500, layers: [...clack(2.1, 0, 0.5, 0.026), ...clack(2.2, 0.07, 0.5, 0.034)] },
  reorder: { cutoff: 7000, layers: [...clack(1.5, 0, 0.38, 0.015), slide(1400, 2400, 0.2, 0.015, 0.035, 0.015), ...clack(1.1, 0.075, 0.45, 0.018)] },

  stamp: { cutoff: 4500, layers: [...clack(1.6, 0, 0.3, 0.016), ...clack(2.5, 0.03, 0.7, 0.07), slide(700, 500, 0.35, 0.004, 0.06, 0.03), ...clack(1.4, 0.19, 0.2, 0.018)] },
  reject: { cutoff: 5000, layers: [...bell(CS6, 0, 0.32, 0.14), ...bell(A5, 0.11, 0.34, 0.18), ...clack(2.4, 0.23, 0.55, 0.06), { wave: 'triangle', freq: 330, at: 0.23, gain: 0.24, decay: 0.2 }] },
  pageTurn: { cutoff: 6500, layers: [slide(1200, 4000, 0.45, 0.04, 0.07), ...ratchet(2, 0.035, 1.3, 1.1, 0.2, 0.12)] },
  attach: { cutoff: 7000, layers: [...clack(1.7, 0, 0.42, 0.018), ...clack(1.05, 0.06, 0.5, 0.018)] },
  send: { cutoff: 7500, layers: [...ratchet(4, 0.026, 1.7, 1, 0.32), slide(1000, 4200, 0.34, 0.05, 0.12, 0.06), ...bell(E6, 0.19, 0.12, 0.14)] },

  shutter: { cutoff: 9000, layers: [...clack(0.9, 0, 0.55, 0.012), slide(2600, 1800, 0.25, 0.01, 0.04, 0.01), ...clack(1.3, 0.075, 0.55, 0.02)] },
  recordStart: { cutoff: 6500, layers: [...clack(1.9, 0, 0.42, 0.03), ...bell(A5, 0.05, 0.36, 0.1), ...bell(CS6, 0.14, 0.38, 0.24)] },
  recordStop: { cutoff: 5500, layers: [...bell(CS6, 0, 0.36, 0.1), ...bell(A5, 0.09, 0.38, 0.2), ...clack(2, 0.18, 0.45, 0.035)] },
  timerTick: { cutoff: 7500, layers: clack(1.15, 0, 0.42, 0.012) },
  timerEnd: { cutoff: 7000, layers: [0, 0.06, 0.12, 0.18, 0.24, 0.3].flatMap((at, i) => bell(i % 2 ? CS6 : C6, at, 0.36, i === 5 ? 0.45 : 0.09)) },

  startup: {
    cutoff: 8000,
    layers: [
      ...clack(2.3, 0, 0.45, 0.05),
      ...ratchet(6, 0.05, 1.9, 1, 0.24, 0.1),
      ...bell(A4, 0.4, 0.3, 0.9),
      ...bell(E5, 0.42, 0.3, 0.9),
      ...bell(CS6, 0.54, 0.34, 0.9),
    ],
  },
  shutdown: { cutoff: 5500, layers: [...bell(E5, 0, 0.32, 0.4), ...bell(A4, 0.12, 0.34, 0.5), ...ratchet(4, 0.07, 1.3, 2, 0.24, 0.12), ...clack(2.6, 0.42, 0.55, 0.07)] },
  connect: { cutoff: 7500, layers: [...clack(1.8, 0, 0.42, 0.018), ...clack(1.1, 0.055, 0.45, 0.018), ...bell(E6, 0.07, 0.2, 0.14)] },
  disconnect: { cutoff: 5500, layers: [...clack(1.1, 0, 0.42, 0.016), slide(2200, 1100, 0.22, 0.01, 0.05, 0.01), ...clack(2, 0.08, 0.48, 0.03)] },
  lock: { cutoff: 6000, layers: [...ratchet(2, 0.035, 1.2, 1.4, 0.32), ...clack(2.1, 0.09, 0.6, 0.035)] },
  unlock: { cutoff: 7500, layers: [...clack(2, 0, 0.42, 0.024), ...ratchet(2, 0.035, 1.4, 1, 0.38, 0.065)] },
  refresh: { cutoff: 6500, layers: [...ratchet(6, 0.03, 1.6, 1, 0.34), ...bell(CS6, 0.18, 0.14, 0.1)] },

  favorite: { cutoff: 8500, layers: [...clack(1.1, 0, 0.32, 0.014), ...bell(CS6, 0.02, 0.32, 0.1), ...bell(A6, 0.08, 0.32, 0.2)] },
  payment: { cutoff: 8000, layers: [...clack(1.5, 0, 0.42, 0.02), ...clack(1.9, 0.06, 0.42, 0.03), ...bell(B5, 0.11, 0.38, 0.5), ...bell(E6, 0.11, 0.26, 0.5)] },
  levelUp: {
    cutoff: 8500,
    layers: [
      ...ratchet(5, 0.05, 1.8, 0.95, 0.22),
      ...bell(A5, 0, 0.3, 0.16),
      ...bell(CS6, 0.08, 0.3, 0.16),
      ...bell(E6, 0.16, 0.32, 0.2),
      ...bell(A6, 0.28, 0.34, 0.8),
      ...bell(CS6, 0.28, 0.26, 0.8),
      ...bell(A4, 0.28, 0.24, 0.8),
    ],
  },

  callIncoming: { cutoff: 7500, layers: [0, 0.68].flatMap((at) => Array.from({ length: 9 }, (_, i) => bell(i % 2 ? A5 : B5, at + i * 0.045, 0.32, i === 8 ? 0.3 : 0.08)).flat()) },
  callEnd: { cutoff: 4500, layers: [...clack(1.9, 0, 0.5, 0.035), ...clack(1.4, 0.05, 0.26, 0.02), ...bell(A5, 0.1, 0.32, 0.12), ...bell(E5, 0.21, 0.36, 0.28)] },
  voiceStart: { cutoff: 7500, layers: [...clack(1.2, 0, 0.42, 0.014), ...bell(B5, 0.03, 0.34, 0.09), ...bell(E6, 0.1, 0.36, 0.2)] },
  voiceStop: { cutoff: 6000, layers: [...bell(E6, 0, 0.34, 0.08), ...bell(B5, 0.07, 0.34, 0.12), ...clack(1.7, 0.13, 0.42, 0.022)] },
  mute: { cutoff: 3500, layers: [slide(1400, 700, 0.4, 0.008, 0.04), ...clack(1.9, 0.04, 0.5, 0.032)] },
  unmute: { cutoff: 7000, layers: [...clack(1.7, 0, 0.42, 0.016), slide(800, 2300, 0.4, 0.02, 0.05, 0.01), ...clack(1.05, 0.075, 0.32, 0.014)] },
  correct: { cutoff: 8000, layers: [...bell(E6, 0, 0.36, 0.13), ...bell(CS6, 0.11, 0.36, 0.15), ...bell(E6, 0.24, 0.36, 0.13), ...bell(CS6, 0.35, 0.4, 0.5)] },
  incorrect: { cutoff: 3200, layers: [...ratchet(8, 0.034, 2.2, 2.7, 0.42), { wave: 'square', freq: 220, gain: 0.16, hold: 0.24, decay: 0.05 }, { wave: 'triangle', freq: 440, gain: 0.2, hold: 0.24, decay: 0.05 }] },
  cartAdd: { cutoff: 7000, layers: [slide(2200, 1200, 0.28, 0.01, 0.04), ...clack(1.9, 0.04, 0.5, 0.03), ...bell(CS6, 0.09, 0.26, 0.14)] },
  cartRemove: { cutoff: 5500, layers: [...clack(1.4, 0, 0.38, 0.016), slide(1100, 2200, 0.3, 0.02, 0.04, 0.015), ...clack(2.3, 0.1, 0.45, 0.034)] },
  zoomIn: { cutoff: 7500, layers: ratchet(4, 0.026, 1.7, 0.95, 0.44) },
  zoomOut: { cutoff: 6000, layers: ratchet(4, 0.026, 0.95, 1.8, 0.44) },
  expand: { cutoff: 7000, layers: [...clack(1.6, 0, 0.42, 0.014), ...clack(1.15, 0.042, 0.46, 0.02)] },
  collapse: { cutoff: 5500, layers: [...clack(1.15, 0, 0.4, 0.012), ...clack(1.9, 0.042, 0.5, 0.026)] },
};
