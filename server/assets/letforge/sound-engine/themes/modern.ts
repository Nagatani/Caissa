import type { SoundId } from '../catalog';
import type { Layer, NoiseLayer, Recipe, ToneLayer } from '../types';

// Modern: 浅い FM で艶を足したサイン波と、帯域を絞った極短ノイズ。D メジャー系。

const D4 = 293.66;
const A4 = 440;
const D5 = 587.33;
const FS5 = 739.99;
const A5 = 880;
const B5 = 987.77;
const D6 = 1174.66;
const E6 = 1318.51;
const FS6 = 1479.98;
const A6 = 1760;

/** ガラスのような丸い単音 */
const glass = (freq: number, at: number, gain: number, decay: number): Layer[] => [
  { wave: 'sine', freq, at, gain, attack: 0.004, decay, fm: { ratio: 2, index: 0.5, decay: decay * 0.4 } },
  { wave: 'sine', freq: freq * 3, at, gain: gain * 0.08, attack: 0.002, decay: decay * 0.3 },
];

/** 指先が触れた瞬間の質感 */
const tick = (freq: number, gain: number, decay = 0.012, at = 0): NoiseLayer => ({
  wave: 'noise',
  at,
  gain,
  decay,
  filter: { type: 'bandpass', freq, q: 1.4 },
});

/** わずかにピッチが動く短い胴鳴り */
const body = (freq: number, freqEnd: number, gain: number, decay: number, at = 0): ToneLayer => ({
  wave: 'sine',
  freq,
  freqEnd,
  at,
  gain,
  attack: 0.002,
  decay,
});

/** 空気が動くような遷移音 */
const air = (from: number, to: number, gain: number, attack: number, decay: number): NoiseLayer => ({
  wave: 'noise',
  gain,
  attack,
  decay,
  filter: { type: 'bandpass', freq: from, freqEnd: to, q: 1.1 },
});

export const modern: Record<SoundId, Recipe> = {
  buttonPrimary: { cutoff: 7000, layers: [body(980, 620, 0.5, 0.06), body(1960, 1500, 0.1, 0.025), tick(3200, 0.25)] },
  buttonSecondary: { cutoff: 5500, layers: [body(720, 520, 0.5, 0.045), tick(2400, 0.18)] },
  softTap: { cutoff: 2600, jitter: 0.02, layers: [body(520, 400, 0.5, 0.04), tick(1500, 0.08)] },
  mechKey: {
    cutoff: 9000,
    jitter: 0.03,
    layers: [tick(4200, 0.5, 0.01), body(340, 210, 0.35, 0.035, 0.002), tick(2600, 0.22, 0.014, 0.038)],
  },

  toggleOn: { cutoff: 7000, layers: [body(A4 * 1.5, D5 * 1.5, 0.35, 0.05), ...glass(D6, 0.045, 0.4, 0.11), tick(3000, 0.15)] },
  toggleOff: { cutoff: 5000, layers: [...glass(A5, 0, 0.35, 0.07), body(D5, D5 * 0.92, 0.42, 0.09, 0.045), tick(2200, 0.12)] },
  checkboxOn: { cutoff: 7500, layers: [body(A5, D6, 0.45, 0.07), tick(3800, 0.25), ...glass(FS6, 0.03, 0.15, 0.09)] },
  checkboxOff: { cutoff: 5000, layers: [body(B5, FS5, 0.45, 0.06), tick(2400, 0.18)] },
  tabSwitch: { cutoff: 6000, layers: [body(A5, A5 * 1.04, 0.4, 0.04), tick(2800, 0.2), body(D6, D6, 0.12, 0.05, 0.018)] },

  success: { cutoff: 8000, layers: [...glass(A5, 0, 0.36, 0.22), ...glass(D6, 0.085, 0.42, 0.38)] },
  complete: {
    cutoff: 9000,
    layers: [
      ...glass(D5, 0, 0.3, 0.55),
      ...glass(FS5, 0.07, 0.28, 0.55),
      ...glass(A5, 0.14, 0.28, 0.6),
      ...glass(D6, 0.22, 0.36, 0.85),
      ...glass(FS6, 0.22, 0.12, 0.7),
      { wave: 'triangle', freq: D4, at: 0.22, gain: 0.16, attack: 0.02, decay: 0.7 },
    ],
  },
  warning: { cutoff: 5000, layers: [...glass(FS5, 0, 0.42, 0.16), ...glass(FS5, 0.15, 0.42, 0.26)] },
  error: {
    cutoff: 2200,
    layers: [
      { wave: 'triangle', freq: 277.18, gain: 0.45, attack: 0.004, decay: 0.15 },
      { wave: 'triangle', freq: 207.65, at: 0.11, gain: 0.5, attack: 0.005, decay: 0.26 },
      { wave: 'sine', freq: 103.83, at: 0.11, gain: 0.22, attack: 0.006, decay: 0.24 },
    ],
  },

  message: { cutoff: 7500, layers: [...glass(D6, 0, 0.34, 0.16), ...glass(A5, 0.075, 0.24, 0.16), ...glass(E6, 0.15, 0.4, 0.38)] },
  mention: { cutoff: 9000, layers: [...glass(FS6, 0, 0.38, 0.14), ...glass(A6, 0.09, 0.42, 0.42), ...glass(D6, 0.09, 0.18, 0.4)] },
  reminder: {
    cutoff: 7000,
    layers: [...glass(A5, 0, 0.4, 0.45), ...glass(D6, 0.16, 0.36, 0.5), ...glass(A5, 0.42, 0.28, 0.45), ...glass(D6, 0.58, 0.25, 0.6)],
  },
  badge: { cutoff: 8000, layers: [...glass(E6, 0, 0.4, 0.17), tick(4000, 0.06)] },

  popupOpen: { cutoff: 7000, layers: [body(420, 880, 0.42, 0.11), air(900, 3200, 0.16, 0.03, 0.09), ...glass(D6, 0.06, 0.12, 0.12)] },
  popupClose: { cutoff: 5500, layers: [body(820, 390, 0.42, 0.1), air(2800, 800, 0.14, 0.01, 0.09)] },
  drawerOpen: { cutoff: 6000, layers: [air(500, 2800, 0.4, 0.07, 0.14), body(260, 440, 0.24, 0.17)] },
  drawerClose: { cutoff: 5000, layers: [air(2600, 420, 0.4, 0.04, 0.15), body(420, 240, 0.24, 0.15), body(180, 140, 0.2, 0.05, 0.13)] },
  swipe: { cutoff: 7000, layers: [air(1100, 4200, 0.5, 0.035, 0.1), body(700, 1050, 0.08, 0.08)] },

  pickup: { cutoff: 6000, layers: [body(480, 860, 0.45, 0.07), tick(2800, 0.16)] },
  drop: { cutoff: 3500, layers: [body(400, 170, 0.6, 0.1), tick(1400, 0.24, 0.016)] },
  snap: { cutoff: 8000, layers: [tick(3600, 0.45, 0.01), body(1250, 1180, 0.35, 0.035), body(1660, 1640, 0.2, 0.05, 0.016)] },
  trash: {
    cutoff: 5000,
    layers: [air(3200, 500, 0.4, 0.015, 0.2), body(520, 150, 0.35, 0.2), body(170, 110, 0.4, 0.09, 0.15), tick(1200, 0.2, 0.02, 0.15)],
  },

  hover: { cutoff: 5000, jitter: 0.015, layers: [body(1320, 1400, 0.5, 0.028)] },
  typing: { cutoff: 5000, jitter: 0.05, layers: [tick(2600, 0.4, 0.012), body(560, 430, 0.25, 0.022)] },
  copy: { cutoff: 7500, layers: [tick(3400, 0.25), body(A5, A5, 0.35, 0.04), tick(3800, 0.18, 0.012, 0.065), ...glass(E6, 0.065, 0.32, 0.12)] },
  loaded: { cutoff: 8000, layers: [...glass(D5, 0, 0.3, 0.25), ...glass(A5, 0.09, 0.32, 0.3), ...glass(E6, 0.18, 0.3, 0.5)] },
  undo: { cutoff: 5500, layers: [body(D6, A5, 0.32, 0.06), body(A5, D5, 0.4, 0.1, 0.055), tick(2400, 0.1)] },

  select: { cutoff: 7500, layers: [tick(4200, 0.3, 0.008), body(D6, 1150, 0.4, 0.045), body(A6, 1740, 0.16, 0.04, 0.012)] },
  increase: { cutoff: 7000, jitter: 0.01, layers: [body(700, 990, 0.45, 0.045), tick(3200, 0.12, 0.008)] },
  decrease: { cutoff: 6000, jitter: 0.01, layers: [body(880, 590, 0.45, 0.045), tick(2400, 0.12, 0.008)] },
  limit: { cutoff: 2600, layers: [body(350, 300, 0.5, 0.05), body(350, 280, 0.42, 0.07, 0.07), tick(900, 0.2, 0.015)] },
  reorder: { cutoff: 7000, layers: [tick(3000, 0.3, 0.01), body(620, 740, 0.35, 0.035), tick(3400, 0.25, 0.01, 0.06), body(830, 990, 0.32, 0.045, 0.06)] },

  stamp: { cutoff: 4000, layers: [body(460, 170, 0.6, 0.12), body(220, 110, 0.3, 0.1), tick(700, 0.5, 0.03), tick(1900, 0.12, 0.03, 0.16)] },
  reject: { cutoff: 4500, layers: [...glass(FS5, 0, 0.36, 0.14), ...glass(D5, 0.11, 0.4, 0.18), body(A4, A4 * 0.9, 0.34, 0.24, 0.23)] },
  pageTurn: { cutoff: 7000, layers: [air(1400, 5200, 0.4, 0.045, 0.09), { ...air(4400, 1500, 0.3, 0.012, 0.08), at: 0.12 }] },
  attach: { cutoff: 7500, layers: [tick(2600, 0.35), body(520, 700, 0.3, 0.04), tick(3600, 0.4, 0.01, 0.075), body(D6, D6, 0.32, 0.05, 0.075)] },
  send: { cutoff: 7500, layers: [air(900, 5200, 0.4, 0.05, 0.14), body(520, 1400, 0.3, 0.15), ...glass(E6, 0.13, 0.16, 0.16)] },

  shutter: { cutoff: 9000, layers: [tick(4200, 0.6, 0.014), body(760, 520, 0.2, 0.025), tick(3000, 0.5, 0.018, 0.075), body(600, 420, 0.25, 0.03, 0.075)] },
  recordStart: { cutoff: 7000, layers: [...glass(D5, 0, 0.36, 0.1), ...glass(A5, 0.1, 0.42, 0.26)] },
  recordStop: { cutoff: 6000, layers: [...glass(A5, 0, 0.36, 0.1), ...glass(D5, 0.1, 0.42, 0.26)] },
  timerTick: { cutoff: 5500, layers: [tick(2800, 0.35, 0.01), body(1480, 1400, 0.35, 0.028)] },
  timerEnd: { cutoff: 7000, layers: [...glass(A5, 0, 0.38, 0.1), ...glass(A5, 0.13, 0.38, 0.1), ...glass(D6, 0.26, 0.42, 0.45)] },

  startup: {
    cutoff: 8000,
    layers: [
      { wave: 'triangle', freq: D4, gain: 0.2, attack: 0.06, decay: 1 },
      ...glass(A4, 0.04, 0.26, 0.7),
      ...glass(D5, 0.16, 0.28, 0.7),
      ...glass(A5, 0.3, 0.3, 0.8),
      ...glass(E6, 0.46, 0.24, 0.9),
    ],
  },
  shutdown: { cutoff: 6000, layers: [...glass(E6, 0, 0.26, 0.3), ...glass(A5, 0.13, 0.3, 0.36), ...glass(D5, 0.28, 0.36, 0.6)] },
  connect: { cutoff: 7500, layers: [tick(3000, 0.2), body(D5, D5, 0.36, 0.04), ...glass(A5, 0.06, 0.36, 0.08), ...glass(E6, 0.12, 0.28, 0.16)] },
  disconnect: { cutoff: 5500, layers: [body(E6, E6, 0.26, 0.04), ...glass(A5, 0.06, 0.34, 0.08), body(D5, D5 * 0.9, 0.42, 0.13, 0.12)] },
  lock: { cutoff: 5500, layers: [tick(2000, 0.4, 0.014), body(520, 400, 0.4, 0.045), tick(3000, 0.45, 0.01, 0.065), body(390, 330, 0.4, 0.055, 0.065)] },
  unlock: { cutoff: 7000, layers: [tick(3000, 0.4, 0.01), body(400, 520, 0.36, 0.04), body(660, 980, 0.4, 0.06, 0.06), ...glass(D6, 0.09, 0.2, 0.14)] },
  refresh: { cutoff: 6500, layers: [air(700, 3800, 0.36, 0.08, 0.16), body(A4, A5, 0.24, 0.2), body(D6, D6, 0.16, 0.06, 0.2)] },

  favorite: { cutoff: 8000, layers: [body(620, 1240, 0.42, 0.07), ...glass(FS6, 0.06, 0.34, 0.2), ...glass(A6, 0.12, 0.16, 0.2)] },
  payment: { cutoff: 8500, layers: [tick(3600, 0.15), ...glass(B5, 0, 0.34, 0.1), ...glass(E6, 0.085, 0.42, 0.45), ...glass(B5, 0.085, 0.16, 0.4)] },
  levelUp: {
    cutoff: 9000,
    layers: [
      ...glass(D5, 0, 0.3, 0.14),
      ...glass(FS5, 0.065, 0.3, 0.14),
      ...glass(A5, 0.13, 0.3, 0.16),
      ...glass(D6, 0.195, 0.34, 0.2),
      ...glass(A5, 0.3, 0.24, 0.12),
      ...glass(FS6, 0.38, 0.34, 0.75),
      ...glass(D6, 0.38, 0.24, 0.7),
      { wave: 'triangle', freq: A4, at: 0.38, gain: 0.16, attack: 0.02, decay: 0.6 },
    ],
  },

  callIncoming: { cutoff: 8000, layers: [0, 0.6].flatMap((at) => [...glass(D6, at, 0.36, 0.14), ...glass(FS6, at + 0.09, 0.36, 0.14), ...glass(A6, at + 0.18, 0.36, 0.14), ...glass(FS6, at + 0.27, 0.36, 0.26)]) },
  callEnd: { cutoff: 5000, layers: [...glass(A5, 0, 0.36, 0.1), ...glass(FS5, 0.1, 0.36, 0.1), ...glass(A4, 0.2, 0.42, 0.28)] },
  voiceStart: { cutoff: 7500, layers: [body(A5, E6, 0.4, 0.09), ...glass(E6, 0.07, 0.3, 0.22)] },
  voiceStop: { cutoff: 5500, layers: [body(E6, A5, 0.4, 0.09), ...glass(A5, 0.07, 0.3, 0.16)] },
  mute: { cutoff: 2400, layers: [body(820, 260, 0.5, 0.11), tick(900, 0.4, 0.03, 0.04)] },
  unmute: { cutoff: 7000, layers: [tick(2600, 0.2), body(360, 940, 0.45, 0.09)] },
  correct: { cutoff: 8500, layers: [...glass(FS6, 0, 0.38, 0.12), ...glass(D6, 0.11, 0.38, 0.14), ...glass(FS6, 0.24, 0.36, 0.12), ...glass(D6, 0.35, 0.42, 0.45)] },
  incorrect: { cutoff: 2600, layers: [0, 0.17].flatMap((at) => [{ wave: 'triangle' as const, freq: 233.08, at, gain: 0.42, attack: 0.004, hold: 0.06, decay: 0.07 }, { wave: 'triangle' as const, freq: 349.23, at, gain: 0.3, attack: 0.004, hold: 0.06, decay: 0.07 }]) },
  cartAdd: { cutoff: 7000, layers: [body(980, 480, 0.42, 0.06), tick(1800, 0.2), ...glass(B5, 0.075, 0.36, 0.13)] },
  cartRemove: { cutoff: 5000, layers: [...glass(B5, 0, 0.3, 0.05), body(480, 820, 0.36, 0.04, 0.05), body(420, 280, 0.4, 0.07, 0.1)] },
  zoomIn: { cutoff: 7500, layers: [body(500, 1320, 0.4, 0.1), body(750, 1980, 0.16, 0.1), tick(3400, 0.14)] },
  zoomOut: { cutoff: 6000, layers: [body(1280, 480, 0.4, 0.1), body(1920, 720, 0.16, 0.1), tick(2200, 0.14)] },
  expand: { cutoff: 6500, layers: [body(A4, A4, 0.4, 0.03), body(D5, D5, 0.4, 0.03, 0.035), body(FS5, FS5 * 1.04, 0.42, 0.06, 0.07), tick(3000, 0.14, 0.01, 0.07)] },
  collapse: { cutoff: 4500, layers: [body(FS5, FS5, 0.4, 0.03), body(D5, D5, 0.4, 0.03, 0.035), body(A4, A4 * 0.94, 0.42, 0.06, 0.07), tick(1600, 0.16, 0.014, 0.07)] },
};
