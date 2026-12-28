import type { SoundId } from '../catalog';
import type { Layer, NoiseLayer, Recipe, ToneLayer } from '../types';

// Crystal: グラス・風鈴・オルゴール・氷。高い倍音が細くきらめく。E メジャー。

const E4 = 329.63;
const B4 = 493.88;
const E5 = 659.26;
const FS5 = 739.99;
const G5 = 783.99;
const GS5 = 830.61;
const A5 = 880;
const B5 = 987.77;
const CS6 = 1108.73;
const E6 = 1318.51;
const FS6 = 1479.98;
const GS6 = 1661.22;
const B6 = 1975.53;

/** グラスを軽くはじいた音（1 : 2.32 : 4.25）。わずかにずれた 2 音がゆっくりうねる */
const ting = (freq: number, at: number, gain: number, decay: number): ToneLayer[] => [
  { wave: 'sine', freq, at, gain, attack: 0.002, decay },
  { wave: 'sine', freq: freq * 1.0045, at, gain: gain * 0.45, attack: 0.002, decay: decay * 0.9 },
  { wave: 'sine', freq: freq * 2.32, at, gain: gain * 0.2, decay: decay * 0.4 },
  { wave: 'sine', freq: freq * 4.25, at, gain: gain * 0.05, decay: decay * 0.16 },
];

/** オルゴールの櫛歯。頭に小さな弾きが付く */
const comb = (freq: number, at: number, gain: number, decay: number): Layer[] => [
  { wave: 'sine', freq, at, gain, decay },
  { wave: 'triangle', freq: freq * 2, at, gain: gain * 0.2, decay: decay * 0.45 },
  { wave: 'sine', freq: freq * 5.1, at, gain: gain * 0.07, decay: 0.03 },
];

/** 氷がグラスに当たる、短く濁った音 */
const ice = (freq: number, at: number, gain: number, decay = 0.035): Layer[] => [
  { wave: 'sine', freq, at, gain, decay },
  { wave: 'sine', freq: freq * 1.47, at, gain: gain * 0.6, decay: decay * 0.8 },
  { wave: 'sine', freq: freq * 2.09, at, gain: gain * 0.3, decay: decay * 0.5 },
];

/** グラスの縁をなでる音。立ち上がりが遅い */
const rim = (freq: number, freqEnd: number, gain: number, attack: number, decay: number, at = 0): ToneLayer => ({
  wave: 'sine',
  freq,
  freqEnd,
  at,
  gain,
  attack,
  decay,
  fm: { ratio: 1.005, index: 0.4, indexEnd: 0.4 },
});

/** 霧のような、細い空気の動き */
const mist = (from: number, to: number, gain: number, attack: number, decay: number, at = 0): NoiseLayer => ({
  wave: 'noise',
  at,
  gain,
  attack,
  decay,
  filter: { type: 'bandpass', freq: from, freqEnd: to, q: 2.4 },
});

/** 細かい粒が散る。`from` から `to` へ動く */
const sprinkle = (from: number, to: number, count: number, step: number, gain: number, decay: number, at = 0): ToneLayer[] =>
  Array.from({ length: count }, (_, i) => ({
    wave: 'sine' as const,
    freq: from * (to / from) ** (i / Math.max(1, count - 1)) * (i % 2 ? 1.06 : 1),
    at: at + i * step,
    gain,
    decay,
  }));

export const crystal: Record<SoundId, Recipe> = {
  buttonPrimary: { cutoff: 8000, layers: ting(E6, 0, 0.45, 0.08) },
  buttonSecondary: { cutoff: 7000, layers: ting(B5, 0, 0.45, 0.065) },
  softTap: { cutoff: 4500, jitter: 0.015, layers: [rim(880, 850, 0.45, 0.004, 0.045)] },
  mechKey: { cutoff: 8500, jitter: 0.03, layers: [...ice(1250, 0, 0.42, 0.022), ...ice(980, 0.036, 0.22, 0.02)] },

  toggleOn: { cutoff: 8000, layers: [...ice(980, 0, 0.3, 0.025), ...ting(GS6, 0.045, 0.42, 0.15)] },
  toggleOff: { cutoff: 6500, layers: [...ting(GS6, 0, 0.3, 0.05), ...ice(820, 0.05, 0.42, 0.06)] },
  checkboxOn: { cutoff: 8500, layers: [...ting(CS6, 0, 0.3, 0.04), ...ting(FS6, 0.03, 0.4, 0.1)] },
  checkboxOff: { cutoff: 6500, layers: [...ting(FS6, 0, 0.3, 0.035), ...ting(A5, 0.03, 0.4, 0.07)] },
  tabSwitch: { cutoff: 7500, layers: [...ice(1480, 0, 0.36, 0.03), mist(2400, 3200, 0.14, 0.008, 0.03)] },

  success: { cutoff: 8500, layers: [...ting(B5, 0, 0.36, 0.3), ...ting(E6, 0.09, 0.42, 0.55)] },
  complete: {
    cutoff: 9000,
    layers: [
      ...[E5, GS5, B5, E6].flatMap((freq, i) => comb(freq, i * 0.085, 0.3, 0.6)),
      ...ting(GS6, 0.36, 0.34, 1),
      ...ting(E6, 0.36, 0.28, 1),
      ...comb(E5, 0.36, 0.22, 0.9),
      ...sprinkle(1900, 3000, 6, 0.05, 0.05, 0.14, 0.42),
    ],
  },
  warning: { cutoff: 6000, layers: [...ting(GS5, 0, 0.42, 0.14), ...ting(GS5, 0.13, 0.42, 0.14), ...ting(A5, 0.26, 0.36, 0.26)] },
  error: { cutoff: 4000, layers: [...ice(620, 0, 0.42, 0.13), ...ice(480, 0.12, 0.5, 0.28), rim(E4, 310, 0.2, 0.01, 0.24, 0.12)] },

  message: { cutoff: 8500, layers: [...comb(E6, 0, 0.36, 0.16), ...comb(GS6, 0.08, 0.36, 0.18), ...ting(B5, 0.16, 0.4, 0.4)] },
  mention: { cutoff: 9000, layers: [...ting(B6, 0, 0.36, 0.14), ...ting(GS6, 0.08, 0.36, 0.2), ...ting(E6, 0.16, 0.38, 0.4)] },
  // 風鈴。同じ短冊が、少しずれた間隔で当たる
  reminder: { cutoff: 8500, layers: [...ting(E6, 0, 0.42, 0.7), ...ting(CS6, 0.21, 0.3, 0.6), ...ting(E6, 0.34, 0.24, 0.6), ...ting(FS6, 0.66, 0.34, 0.9)] },
  badge: { cutoff: 8500, layers: ting(B6, 0, 0.4, 0.16) },

  popupOpen: { cutoff: 8000, layers: [rim(E5, B5, 0.3, 0.03, 0.09), ...sprinkle(1400, 2200, 3, 0.03, 0.18, 0.07, 0.03)] },
  popupClose: { cutoff: 6500, layers: [rim(B5, E5, 0.36, 0.006, 0.1), ...sprinkle(1900, 1200, 2, 0.03, 0.14, 0.05)] },
  drawerOpen: { cutoff: 7500, layers: [mist(900, 3400, 0.6, 0.08, 0.13), rim(440, 740, 0.24, 0.07, 0.13)] },
  drawerClose: { cutoff: 6000, layers: [mist(3000, 800, 0.6, 0.03, 0.14), ...ice(700, 0.15, 0.36, 0.05)] },
  swipe: { cutoff: 8000, layers: [mist(1500, 4200, 0.6, 0.04, 0.09), ...sprinkle(1500, 2400, 4, 0.02, 0.08, 0.04, 0.02)] },

  pickup: { cutoff: 7500, layers: [rim(740, 1250, 0.45, 0.005, 0.07)] },
  drop: { cutoff: 5000, layers: [...ice(560, 0, 0.5, 0.08), rim(520, 430, 0.3, 0.003, 0.08)] },
  snap: { cutoff: 9000, layers: [...ice(1850, 0, 0.4, 0.02), ...ting(E6, 0.012, 0.26, 0.04)] },
  // 小さな氷が落ちていく
  trash: { cutoff: 6500, layers: [1500, 1230, 990, 780, 600].flatMap((freq, i) => ice(freq, i * 0.042 + (i % 2) * 0.008, 0.36, 0.05)) },

  hover: { cutoff: 6500, jitter: 0.015, layers: [rim(1760, 1800, 0.4, 0.003, 0.028)] },
  typing: { cutoff: 7000, jitter: 0.05, layers: ice(1100, 0, 0.36, 0.018) },
  copy: { cutoff: 8500, layers: [...ice(1320, 0, 0.32, 0.028), ...ting(B6, 0.065, 0.36, 0.1)] },
  loaded: { cutoff: 8500, layers: [...comb(E5, 0, 0.34, 0.3), ...comb(B5, 0.1, 0.34, 0.34), ...ting(FS6, 0.2, 0.38, 0.6)] },
  undo: { cutoff: 7000, layers: [...ting(E6, 0, 0.32, 0.05), ...ting(CS6, 0.045, 0.32, 0.06), ...ting(A5, 0.09, 0.38, 0.12)] },

  select: { cutoff: 8500, layers: [...ice(1650, 0, 0.38, 0.018), ...ting(E6, 0.006, 0.3, 0.05)] },
  increase: { cutoff: 8000, jitter: 0.01, layers: [rim(990, 1480, 0.42, 0.003, 0.05)] },
  decrease: { cutoff: 6500, jitter: 0.01, layers: [rim(1320, 830, 0.42, 0.003, 0.05)] },
  limit: { cutoff: 4500, layers: [...ice(610, 0, 0.42, 0.04), ...ice(590, 0.075, 0.42, 0.055)] },
  reorder: { cutoff: 8000, layers: [...ice(1000, 0, 0.36, 0.03), ...ting(CS6, 0.04, 0.2, 0.04), ...ice(1330, 0.08, 0.38, 0.04)] },

  stamp: { cutoff: 5500, layers: [...ice(1180, 0, 0.24, 0.02), ...ice(470, 0.025, 0.55, 0.12), mist(900, 700, 0.5, 0.003, 0.05, 0.025), ...ting(E6, 0.12, 0.12, 0.2)] },
  reject: { cutoff: 6000, layers: [...ting(B5, 0, 0.36, 0.15), ...ting(G5, 0.12, 0.38, 0.2), ...ting(E5, 0.24, 0.42, 0.36)] },
  pageTurn: { cutoff: 7500, layers: [mist(1600, 4200, 0.55, 0.05, 0.07), mist(3800, 1700, 0.5, 0.01, 0.09, 0.13)] },
  attach: { cutoff: 8000, layers: [...ice(880, 0, 0.36, 0.03), ...ice(1480, 0.075, 0.42, 0.045)] },
  send: { cutoff: 8500, layers: [mist(1200, 4400, 0.45, 0.06, 0.13), ...sprinkle(1000, 2500, 6, 0.028, 0.18, 0.09, 0.02)] },

  shutter: { cutoff: 9000, layers: [...ice(2100, 0, 0.4, 0.016), mist(3000, 2200, 0.4, 0.004, 0.03, 0.015), ...ice(1560, 0.08, 0.42, 0.026)] },
  recordStart: { cutoff: 7500, layers: [...ting(E5, 0, 0.36, 0.13), ...ting(B5, 0.11, 0.42, 0.32)] },
  recordStop: { cutoff: 6500, layers: [...ting(B5, 0, 0.36, 0.13), ...ting(E5, 0.11, 0.42, 0.32)] },
  timerTick: { cutoff: 7500, layers: ice(1400, 0, 0.4, 0.022) },
  timerEnd: { cutoff: 8500, layers: [0, 0.1, 0.2, 0.36, 0.46, 0.56].flatMap((at, i) => ting(i % 3 === 2 ? E6 : GS6, at, 0.36, i === 5 ? 0.5 : 0.12)) },

  startup: {
    cutoff: 8500,
    layers: [
      rim(E4, E4, 0.26, 0.2, 0.9),
      rim(B4, B4, 0.22, 0.25, 0.85, 0.05),
      ...comb(E5, 0.14, 0.28, 0.6),
      ...comb(B5, 0.27, 0.28, 0.6),
      ...comb(FS6, 0.4, 0.26, 0.6),
      ...ting(GS6, 0.55, 0.34, 1.1),
    ],
  },
  shutdown: { cutoff: 7000, layers: [...ting(GS6, 0, 0.3, 0.3), ...ting(E6, 0.14, 0.32, 0.36), ...ting(B5, 0.29, 0.34, 0.45), ...ting(E5, 0.46, 0.38, 0.8)] },
  connect: { cutoff: 8500, layers: [...ting(E5, 0, 0.34, 0.06), ...ting(B5, 0.06, 0.34, 0.08), ...ting(E6, 0.12, 0.36, 0.18)] },
  disconnect: { cutoff: 6500, layers: [...ting(E6, 0, 0.32, 0.05), ...ting(B5, 0.06, 0.34, 0.07), ...ice(E5, 0.12, 0.42, 0.11)] },
  lock: { cutoff: 6500, layers: [...ice(1080, 0, 0.36, 0.026), ...ice(700, 0.07, 0.46, 0.055)] },
  unlock: { cutoff: 8000, layers: [...ice(720, 0, 0.36, 0.035), ...ice(1080, 0.06, 0.34, 0.03), ...ting(GS6, 0.1, 0.28, 0.14)] },
  refresh: { cutoff: 8000, layers: [mist(1200, 3600, 0.4, 0.07, 0.13), ...sprinkle(1200, 1700, 3, 0.03, 0.16, 0.05, 0.03), ...sprinkle(1700, 1250, 3, 0.03, 0.16, 0.06, 0.13)] },

  favorite: { cutoff: 8500, layers: [...comb(B5, 0, 0.34, 0.07), ...ting(GS6, 0.05, 0.38, 0.2), ...sprinkle(2300, 3000, 3, 0.035, 0.07, 0.08, 0.08)] },
  payment: { cutoff: 8500, layers: [...ice(1760, 0, 0.26, 0.022), ...ice(1580, 0.045, 0.26, 0.022), ...ting(FS6, 0.1, 0.34, 0.45), ...ting(B5, 0.1, 0.34, 0.5)] },
  levelUp: {
    cutoff: 9000,
    layers: [
      ...[B4, E5, GS5, B5, E6, GS6].flatMap((freq, i) => comb(freq, i * 0.06, 0.3, 0.24)),
      ...ting(B6, 0.42, 0.28, 0.9),
      ...ting(E6, 0.42, 0.34, 1),
      ...ting(E5, 0.42, 0.28, 0.9),
      ...sprinkle(1700, 3200, 7, 0.04, 0.05, 0.1, 0.46),
    ],
  },

  callIncoming: { cutoff: 8500, layers: [0, 0.62].flatMap((at) => [E6, B5, GS6, E6].flatMap((freq, i) => comb(freq, at + i * 0.09, 0.36, i === 3 ? 0.3 : 0.14))) },
  callEnd: { cutoff: 6500, layers: [...ting(FS5, 0, 0.38, 0.13), ...ting(FS5, 0.14, 0.34, 0.13), ...ting(B4, 0.28, 0.42, 0.34)] },
  voiceStart: { cutoff: 8000, layers: [rim(GS5, E6, 0.34, 0.03, 0.12), ...ting(E6, 0.1, 0.34, 0.2)] },
  voiceStop: { cutoff: 6500, layers: [...ting(E6, 0, 0.28, 0.06), rim(E6, GS5, 0.38, 0.01, 0.18, 0.03)] },
  mute: { cutoff: 3200, layers: [rim(E6, 560, 0.42, 0.003, 0.08), ...ice(540, 0.05, 0.3, 0.04)] },
  unmute: { cutoff: 7500, layers: [...ice(600, 0, 0.3, 0.025), rim(620, 1400, 0.38, 0.01, 0.1, 0.02)] },
  correct: { cutoff: 9000, layers: [...ting(E6, 0, 0.36, 0.12), ...ting(CS6, 0.1, 0.4, 0.5), ...ting(CS6 / 2, 0.1, 0.2, 0.4)] },
  incorrect: { cutoff: 4200, layers: [rim(B4, 470, 0.4, 0.008, 0.12), rim(466, 380, 0.45, 0.008, 0.28, 0.14), ...ice(466, 0.14, 0.2, 0.12)] },
  cartAdd: { cutoff: 8000, layers: [...ice(1240, 0, 0.32, 0.024), ...ice(860, 0.045, 0.38, 0.035), ...ting(E6, 0.1, 0.3, 0.13)] },
  cartRemove: { cutoff: 6500, layers: [...ting(E6, 0, 0.28, 0.04), ...ice(960, 0.045, 0.34, 0.03), ...ice(640, 0.095, 0.4, 0.06)] },
  zoomIn: { cutoff: 8500, layers: sprinkle(900, 1900, 5, 0.021, 0.32, 0.045) },
  zoomOut: { cutoff: 7000, layers: sprinkle(1750, 780, 5, 0.021, 0.32, 0.045) },
  expand: { cutoff: 7500, layers: [...ting(A5, 0, 0.36, 0.05), ...ting(CS6, 0.045, 0.38, 0.09)] },
  collapse: { cutoff: 6500, layers: [...ting(CS6, 0, 0.36, 0.045), ...ting(FS5, 0.045, 0.4, 0.09)] },
};
