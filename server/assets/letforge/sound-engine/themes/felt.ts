import type { SoundId } from '../catalog';
import type { Layer, NoiseLayer, Recipe, ToneLayer } from '../types';

// Felt: 弱音ペダルを踏んだピアノ。柔らかいハンマーの当たりと、丸い整数倍音。F メジャー。

const F3 = 174.61;
const C4 = 261.63;
const CS4 = 277.18;
const F4 = 349.23;
const G4 = 392;
const A4 = 440;
const C5 = 523.25;
const D5 = 587.33;
const E5 = 659.26;
const F5 = 698.46;
const G5 = 783.99;
const A5 = 880;
const BB5 = 932.33;
const C6 = 1046.5;
const D6 = 1174.66;
const F6 = 1396.91;

/** フェルトが弦や机に触れる、くぐもった当たり */
const pad = (freq: number, gain: number, decay = 0.03, at = 0): NoiseLayer => ({
  wave: 'noise',
  at,
  gain,
  attack: 0.003,
  decay,
  filter: { type: 'bandpass', freq, q: 0.9 },
});

/** ピアノの単音。倍音はわずかに上へずれ、高いものほど早く消える */
const key = (freq: number, at: number, gain: number, decay: number): Layer[] => [
  { wave: 'sine', freq, at, gain, attack: 0.005, decay },
  { wave: 'sine', freq: freq * 2.003, at, gain: gain * 0.3, attack: 0.004, decay: decay * 0.6 },
  { wave: 'sine', freq: freq * 3.01, at, gain: gain * 0.1, attack: 0.003, decay: decay * 0.35 },
  pad(freq * 1.2, gain * 0.3, 0.025, at),
];

/** 音程が動く、柔らかい胴鳴り */
const hum = (freq: number, freqEnd: number, gain: number, decay: number, at = 0): ToneLayer => ({
  wave: 'sine',
  freq,
  freqEnd,
  at,
  gain,
  attack: 0.005,
  decay,
});

/** 布や厚紙が動く音 */
const cloth = (from: number, to: number, gain: number, attack: number, decay: number, at = 0): NoiseLayer => ({
  wave: 'noise',
  at,
  gain,
  attack,
  decay,
  filter: { type: 'bandpass', freq: from, freqEnd: to, q: 0.7 },
});

export const felt: Record<SoundId, Recipe> = {
  buttonPrimary: { cutoff: 4000, layers: key(F5, 0, 0.45, 0.08) },
  buttonSecondary: { cutoff: 3200, layers: key(C5, 0, 0.45, 0.07) },
  softTap: { cutoff: 1800, jitter: 0.015, layers: [hum(420, 380, 0.45, 0.05), pad(700, 0.25)] },
  mechKey: { cutoff: 4000, jitter: 0.03, layers: [pad(1500, 0.5, 0.02), hum(380, 300, 0.35, 0.035), pad(900, 0.25, 0.025, 0.045)] },

  toggleOn: { cutoff: 4500, layers: [...key(C5, 0, 0.36, 0.07), ...key(F5, 0.065, 0.42, 0.14)] },
  toggleOff: { cutoff: 3500, layers: [...key(F5, 0, 0.36, 0.07), ...key(C5, 0.065, 0.42, 0.14)] },
  checkboxOn: { cutoff: 4500, layers: [pad(1600, 0.25, 0.015), ...key(A5, 0.008, 0.4, 0.08)] },
  checkboxOff: { cutoff: 3500, layers: [pad(1100, 0.25, 0.018), ...key(D5, 0.008, 0.4, 0.07)] },
  tabSwitch: { cutoff: 4000, layers: [...key(G5, 0, 0.36, 0.05), pad(1400, 0.2, 0.02, 0.025)] },

  success: { cutoff: 5000, layers: [...key(C5, 0, 0.36, 0.3), ...key(A5, 0.1, 0.42, 0.5)] },
  complete: {
    cutoff: 5500,
    layers: [
      ...key(F4, 0, 0.36, 0.7),
      ...key(A4, 0.09, 0.32, 0.7),
      ...key(C5, 0.18, 0.32, 0.7),
      ...key(F5, 0.29, 0.38, 1),
      ...key(A5, 0.29, 0.22, 0.9),
      ...key(F3, 0.29, 0.26, 0.9),
    ],
  },
  warning: { cutoff: 3800, layers: [...key(G5, 0, 0.42, 0.18), ...key(G5, 0.17, 0.42, 0.3)] },
  error: { cutoff: 2400, layers: [...key(F4, 0, 0.42, 0.2), ...key(CS4, 0.13, 0.5, 0.36), pad(450, 0.2, 0.05, 0.13)] },

  message: { cutoff: 5000, layers: [...key(A5, 0, 0.36, 0.2), ...key(C6, 0.11, 0.4, 0.4)] },
  mention: { cutoff: 5500, layers: [...key(C6, 0, 0.38, 0.16), ...key(F6, 0.1, 0.4, 0.42), ...key(A5, 0.1, 0.18, 0.4)] },
  reminder: { cutoff: 4500, layers: [...key(F5, 0, 0.4, 0.4), ...key(C6, 0.18, 0.34, 0.45), ...key(F5, 0.46, 0.28, 0.4), ...key(C6, 0.64, 0.24, 0.6)] },
  badge: { cutoff: 5000, layers: key(D6, 0, 0.4, 0.17) },

  popupOpen: { cutoff: 4500, layers: [cloth(600, 2000, 0.2, 0.03, 0.08), ...key(F5, 0.02, 0.3, 0.1), ...key(A5, 0.07, 0.3, 0.14)] },
  popupClose: { cutoff: 3500, layers: [cloth(1800, 600, 0.2, 0.012, 0.09), ...key(A5, 0, 0.28, 0.07), ...key(F5, 0.05, 0.34, 0.11)] },
  drawerOpen: { cutoff: 4000, layers: [cloth(400, 1800, 0.42, 0.07, 0.14), hum(280, 420, 0.24, 0.17)] },
  drawerClose: { cutoff: 3200, layers: [cloth(1700, 380, 0.42, 0.04, 0.14), hum(400, 270, 0.24, 0.15), pad(420, 0.4, 0.04, 0.15)] },
  swipe: { cutoff: 4800, layers: [cloth(900, 2800, 0.5, 0.035, 0.1), hum(600, 820, 0.08, 0.08)] },

  pickup: { cutoff: 3800, layers: [hum(420, 640, 0.42, 0.07), pad(1100, 0.25, 0.025)] },
  drop: { cutoff: 2600, layers: [hum(400, 240, 0.5, 0.1), pad(520, 0.5, 0.045)] },
  snap: { cutoff: 5000, layers: [pad(1900, 0.5, 0.014), hum(900, 860, 0.36, 0.04, 0.004)] },
  trash: { cutoff: 3500, layers: [cloth(2200, 500, 0.42, 0.012, 0.18), hum(460, 220, 0.3, 0.18), pad(480, 0.5, 0.06, 0.16)] },

  hover: { cutoff: 3500, jitter: 0.015, layers: [hum(1050, 1080, 0.45, 0.03)] },
  typing: { cutoff: 3500, jitter: 0.06, layers: [pad(1400, 0.45, 0.016), hum(480, 420, 0.25, 0.025)] },
  copy: { cutoff: 4500, layers: [...key(G5, 0, 0.34, 0.05), ...key(C6, 0.075, 0.38, 0.12)] },
  loaded: { cutoff: 5000, layers: [...key(F4, 0, 0.34, 0.35), ...key(C5, 0.11, 0.34, 0.4), ...key(G5, 0.22, 0.38, 0.6)] },
  undo: { cutoff: 3800, layers: [...key(A5, 0, 0.34, 0.07), ...key(E5, 0.07, 0.4, 0.13)] },

  select: { cutoff: 4800, layers: [pad(1900, 0.35, 0.012), ...key(C6, 0.004, 0.38, 0.06)] },
  increase: { cutoff: 4200, jitter: 0.01, layers: [hum(560, 900, 0.42, 0.055), pad(1500, 0.18, 0.014)] },
  decrease: { cutoff: 3200, jitter: 0.01, layers: [hum(820, 460, 0.42, 0.055), pad(900, 0.18, 0.014)] },
  limit: { cutoff: 2200, layers: [hum(340, 310, 0.42, 0.05), pad(500, 0.35, 0.03), hum(340, 300, 0.42, 0.07, 0.08), pad(480, 0.35, 0.035, 0.08)] },
  reorder: { cutoff: 4200, layers: [...key(D5, 0, 0.32, 0.045), cloth(900, 1800, 0.16, 0.015, 0.04, 0.02), ...key(G5, 0.07, 0.36, 0.07)] },

  stamp: { cutoff: 3400, layers: [pad(1500, 0.5, 0.02), hum(640, 560, 0.24, 0.03), hum(420, 210, 0.5, 0.13, 0.02), pad(520, 0.6, 0.05, 0.02), cloth(1600, 800, 0.16, 0.015, 0.06, 0.18)] },
  reject: { cutoff: 3500, layers: [...key(C5, 0, 0.36, 0.17), ...key(A4, 0.12, 0.38, 0.2), ...key(F4, 0.25, 0.42, 0.32)] },
  pageTurn: { cutoff: 5000, layers: [cloth(900, 3200, 0.45, 0.05, 0.09), cloth(2800, 900, 0.36, 0.012, 0.09, 0.13)] },
  attach: { cutoff: 4200, layers: [pad(1600, 0.4, 0.02), ...key(C5, 0, 0.3, 0.05), ...key(A5, 0.075, 0.38, 0.08)] },
  send: { cutoff: 4800, layers: [cloth(700, 3000, 0.4, 0.055, 0.14), ...key(C5, 0.02, 0.22, 0.1), ...key(G5, 0.1, 0.28, 0.16)] },

  shutter: { cutoff: 5500, layers: [pad(2200, 0.6, 0.018), hum(720, 560, 0.2, 0.025), pad(1500, 0.55, 0.026, 0.08), hum(520, 420, 0.24, 0.035, 0.08)] },
  recordStart: { cutoff: 4200, layers: [...key(F4, 0, 0.36, 0.14), ...key(C5, 0.12, 0.42, 0.34)] },
  recordStop: { cutoff: 3600, layers: [...key(C5, 0, 0.36, 0.14), ...key(F4, 0.12, 0.42, 0.34)] },
  timerTick: { cutoff: 4000, layers: [pad(1700, 0.45, 0.012), hum(980, 940, 0.3, 0.028)] },
  timerEnd: { cutoff: 4500, layers: [...key(C6, 0, 0.36, 0.14), ...key(C6, 0.15, 0.36, 0.14), ...key(F5, 0.3, 0.42, 0.55)] },

  startup: {
    cutoff: 5000,
    layers: [
      ...key(F3, 0, 0.34, 1),
      ...key(C4, 0.1, 0.32, 0.9),
      ...key(G4, 0.24, 0.32, 0.9),
      ...key(A4, 0.4, 0.32, 0.9),
      ...key(E5, 0.58, 0.32, 1.1),
    ],
  },
  shutdown: { cutoff: 3800, layers: [...key(E5, 0, 0.32, 0.4), ...key(C5, 0.16, 0.34, 0.45), ...key(F4, 0.34, 0.4, 0.8)] },
  connect: { cutoff: 4500, layers: [...key(F4, 0, 0.34, 0.06), ...key(C5, 0.07, 0.36, 0.08), ...key(G5, 0.14, 0.36, 0.17)] },
  disconnect: { cutoff: 3600, layers: [...key(G5, 0, 0.34, 0.06), ...key(C5, 0.07, 0.36, 0.08), ...key(F4, 0.14, 0.4, 0.15)] },
  lock: { cutoff: 3200, layers: [pad(1200, 0.4, 0.02), hum(480, 440, 0.34, 0.045), pad(620, 0.55, 0.035, 0.075), hum(360, 320, 0.36, 0.06, 0.075)] },
  unlock: { cutoff: 4000, layers: [pad(700, 0.4, 0.025), hum(380, 420, 0.34, 0.045), ...key(F5, 0.075, 0.36, 0.12)] },
  refresh: { cutoff: 4200, layers: [cloth(600, 2200, 0.36, 0.08, 0.14), ...key(D5, 0.03, 0.22, 0.1), ...key(A5, 0.15, 0.24, 0.13)] },

  favorite: { cutoff: 5000, layers: [...key(F5, 0, 0.32, 0.08), ...key(C6, 0.06, 0.34, 0.12), ...key(F6, 0.12, 0.26, 0.2)] },
  payment: { cutoff: 5000, layers: [pad(1500, 0.2, 0.016), ...key(G5, 0, 0.34, 0.14), ...key(C6, 0.1, 0.4, 0.5), ...key(E5, 0.1, 0.2, 0.45)] },
  levelUp: {
    cutoff: 5500,
    layers: [
      ...key(F4, 0, 0.34, 0.2),
      ...key(C5, 0.08, 0.34, 0.2),
      ...key(F5, 0.16, 0.34, 0.22),
      ...key(G5, 0.24, 0.34, 0.22),
      ...key(C6, 0.36, 0.38, 0.95),
      ...key(A5, 0.36, 0.26, 0.9),
      ...key(F4, 0.36, 0.26, 0.9),
    ],
  },

  callIncoming: { cutoff: 5000, layers: [0, 0.68].flatMap((at) => [...key(C6, at, 0.36, 0.2), ...key(A5, at + 0.12, 0.34, 0.2), ...key(D6, at + 0.24, 0.36, 0.35), ...key(F4, at, 0.2, 0.4)]) },
  callEnd: { cutoff: 3500, layers: [...key(G5, 0, 0.36, 0.14), ...key(D5, 0.13, 0.36, 0.16), ...key(G4, 0.27, 0.42, 0.34)] },
  voiceStart: { cutoff: 4800, layers: [...key(A5, 0, 0.34, 0.09), ...key(E5 * 2, 0.08, 0.38, 0.26)] },
  voiceStop: { cutoff: 3800, layers: [...key(E5 * 2, 0, 0.34, 0.08), ...key(A5, 0.08, 0.38, 0.2)] },
  mute: { cutoff: 2000, layers: [hum(640, 350, 0.42, 0.07), pad(650, 0.45, 0.045)] },
  unmute: { cutoff: 4200, layers: [cloth(600, 1700, 0.24, 0.02, 0.04), ...key(C5, 0.02, 0.38, 0.06), hum(520, 860, 0.24, 0.08, 0.03)] },
  correct: { cutoff: 5200, layers: [...key(D6, 0, 0.36, 0.14), ...key(BB5, 0.11, 0.36, 0.16), ...key(D6, 0.25, 0.34, 0.14), ...key(BB5, 0.36, 0.42, 0.5)] },
  incorrect: { cutoff: 2600, layers: [...key(CS4 * 1.5, 0, 0.4, 0.16), ...key(C4 * 1.5, 0, 0.36, 0.16), ...key(CS4 * 1.5, 0.19, 0.4, 0.3), ...key(C4 * 1.5, 0.19, 0.36, 0.3)] },
  cartAdd: { cutoff: 4500, layers: [cloth(1500, 700, 0.24, 0.01, 0.05), hum(520, 330, 0.36, 0.06, 0.03), ...key(D6, 0.1, 0.32, 0.13)] },
  cartRemove: { cutoff: 3500, layers: [...key(D6, 0, 0.3, 0.05), cloth(800, 1700, 0.24, 0.02, 0.05, 0.04), hum(420, 300, 0.4, 0.07, 0.1)] },
  zoomIn: { cutoff: 4500, layers: [...key(F5, 0, 0.32, 0.045), ...key(G5, 0.035, 0.32, 0.045), ...key(C6, 0.07, 0.38, 0.09)] },
  zoomOut: { cutoff: 3500, layers: [...key(C6, 0, 0.32, 0.045), ...key(G5, 0.035, 0.32, 0.045), ...key(C5, 0.07, 0.4, 0.09)] },
  expand: { cutoff: 4000, layers: [...key(A4, 0, 0.34, 0.045), ...key(E5, 0.05, 0.38, 0.08)] },
  collapse: { cutoff: 3200, layers: [...key(E5, 0, 0.34, 0.045), ...key(A4, 0.05, 0.42, 0.08)] },
};
