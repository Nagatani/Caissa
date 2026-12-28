import type { SoundId } from '../catalog';
import type { Layer, NoiseLayer, Recipe, ToneLayer } from '../types';

// Organic: 物体ごとの倍音比をサイン波で重ねるモーダル合成。G メジャーペンタトニック。

const G3 = 196;
const D4 = 293.66;
const E4 = 329.63;
const G4 = 392;
const A4 = 440;
const B4 = 493.88;
const D5 = 587.33;
const E5 = 659.26;
const G5 = 783.99;
const A5 = 880;
const B5 = 987.77;
const D6 = 1174.66;

const partial = (freq: number, at: number, gain: number, decay: number): ToneLayer => ({
  wave: 'sine',
  freq,
  at,
  gain,
  attack: 0.002,
  decay,
});

/** バチや指が当たる瞬間のこすれ */
const knock = (freq: number, gain: number, decay = 0.015, at = 0): NoiseLayer => ({
  wave: 'noise',
  at,
  gain,
  attack: 0.002,
  decay,
  filter: { type: 'bandpass', freq, q: 1.8 },
});

/** マリンバ（1 : 3.93 : 9.2） */
const marimba = (freq: number, at: number, gain: number, decay: number): Layer[] => [
  partial(freq, at, gain, decay),
  partial(freq * 3.93, at, gain * 0.22, decay * 0.3),
  partial(freq * 9.2, at, gain * 0.05, decay * 0.1),
  knock(freq * 2.5, gain * 0.18, 0.012, at),
];

/** 竹・木片（1 : 2.57 : 4.9） */
const wood = (freq: number, at: number, gain: number, decay: number): Layer[] => [
  partial(freq, at, gain, decay),
  partial(freq * 2.57, at, gain * 0.42, decay * 0.55),
  partial(freq * 4.9, at, gain * 0.16, decay * 0.3),
  knock(freq * 3.2, gain * 0.45, 0.014, at),
];

/** 水滴。気泡が縮むにつれて共鳴が上がる */
const droplet = (from: number, to: number, at: number, gain: number, decay: number): Layer[] => [
  { ...partial(from, at, gain, decay), freqEnd: to, attack: 0.003 },
  { ...partial(from * 1.9, at, gain * 0.12, decay * 0.5), freqEnd: to * 1.9 },
];

/** 葉や布がこすれる音 */
const rustle = (from: number, to: number, gain: number, attack: number, decay: number, at = 0): NoiseLayer => ({
  wave: 'noise',
  at,
  gain,
  attack,
  decay,
  filter: { type: 'bandpass', freq: from, freqEnd: to, q: 0.8 },
});

export const organic: Record<SoundId, Recipe> = {
  buttonPrimary: { cutoff: 6000, layers: wood(520, 0, 0.5, 0.08) },
  buttonSecondary: { cutoff: 4500, layers: wood(390, 0, 0.5, 0.065) },
  softTap: { cutoff: 1800, jitter: 0.03, layers: [partial(310, 0, 0.5, 0.06), knock(700, 0.2, 0.02)] },
  mechKey: { cutoff: 6500, jitter: 0.04, layers: [...wood(860, 0, 0.4, 0.035), ...wood(610, 0.042, 0.16, 0.03)] },

  toggleOn: { cutoff: 6000, layers: [...wood(G4, 0, 0.35, 0.06), ...marimba(D5, 0.06, 0.45, 0.17)] },
  toggleOff: { cutoff: 4500, layers: [...wood(D5, 0, 0.35, 0.05), ...marimba(G4, 0.06, 0.45, 0.16)] },
  checkboxOn: { cutoff: 6000, layers: [...wood(680, 0, 0.3, 0.04), ...droplet(620, 1250, 0.025, 0.4, 0.08)] },
  checkboxOff: { cutoff: 4000, layers: [...wood(560, 0, 0.42, 0.05), ...droplet(760, 480, 0.02, 0.22, 0.06)] },
  tabSwitch: { cutoff: 5500, layers: [...wood(620, 0, 0.42, 0.045), ...wood(830, 0.028, 0.22, 0.045)] },

  success: { cutoff: 6500, layers: [...marimba(G4, 0, 0.4, 0.26), ...marimba(D5, 0.095, 0.45, 0.42)] },
  complete: {
    cutoff: 7000,
    layers: [
      ...marimba(G4, 0, 0.36, 0.5),
      ...marimba(B4, 0.085, 0.36, 0.5),
      ...marimba(D5, 0.17, 0.38, 0.55),
      ...marimba(G5, 0.265, 0.44, 0.8),
      ...marimba(G3, 0.265, 0.3, 0.8),
      ...marimba(B5, 0.35, 0.14, 0.6),
    ],
  },
  warning: { cutoff: 4500, layers: [...wood(A4, 0, 0.45, 0.13), ...wood(A4, 0.15, 0.45, 0.2)] },
  error: {
    cutoff: 2600,
    layers: [...wood(329.63, 0, 0.45, 0.14), ...wood(233.08, 0.125, 0.55, 0.28), knock(480, 0.2, 0.03, 0.125)],
  },

  message: { cutoff: 6000, layers: [...droplet(520, 980, 0, 0.42, 0.11), ...droplet(720, 1420, 0.11, 0.42, 0.17)] },
  mention: { cutoff: 7000, layers: [...marimba(A5, 0, 0.38, 0.2), ...marimba(D6, 0.09, 0.42, 0.36), ...droplet(900, 1700, 0.09, 0.12, 0.12)] },
  reminder: {
    cutoff: 6000,
    layers: [...marimba(E5, 0, 0.42, 0.36), ...marimba(G5, 0.16, 0.38, 0.4), ...marimba(E5, 0.4, 0.3, 0.36), ...marimba(G5, 0.56, 0.27, 0.5)],
  },
  badge: { cutoff: 6500, layers: droplet(850, 1650, 0, 0.45, 0.12) },

  popupOpen: { cutoff: 5000, layers: [...droplet(330, 780, 0, 0.45, 0.12), ...marimba(D5, 0.055, 0.2, 0.14)] },
  popupClose: { cutoff: 4000, layers: [...droplet(700, 310, 0, 0.45, 0.1), ...wood(310, 0.06, 0.2, 0.05)] },
  drawerOpen: { cutoff: 4500, layers: [rustle(600, 2200, 0.42, 0.06, 0.13), ...wood(E4, 0.12, 0.28, 0.08)] },
  drawerClose: { cutoff: 3500, layers: [rustle(2000, 500, 0.42, 0.035, 0.13), ...wood(230, 0.12, 0.4, 0.08)] },
  swipe: { cutoff: 5500, layers: [rustle(1300, 3400, 0.5, 0.03, 0.09), rustle(2600, 3800, 0.18, 0.015, 0.05, 0.06)] },

  pickup: { cutoff: 5000, layers: [...droplet(400, 720, 0, 0.4, 0.07), knock(1500, 0.18)] },
  drop: { cutoff: 3000, layers: [...wood(215, 0, 0.55, 0.11), knock(600, 0.3, 0.025)] },
  snap: { cutoff: 7000, layers: [...wood(980, 0, 0.42, 0.035), ...wood(1310, 0.022, 0.25, 0.04)] },
  trash: {
    cutoff: 4000,
    layers: [rustle(2600, 700, 0.42, 0.012, 0.1), rustle(1800, 500, 0.35, 0.02, 0.12, 0.08), ...wood(165, 0.17, 0.5, 0.12)],
  },

  hover: { cutoff: 3500, jitter: 0.03, layers: [partial(B5, 0, 0.45, 0.035), knock(2200, 0.06, 0.01)] },
  typing: { cutoff: 5000, jitter: 0.08, layers: wood(740, 0, 0.4, 0.028) },
  copy: { cutoff: 6000, layers: [...wood(G5, 0, 0.36, 0.05), ...wood(D6, 0.075, 0.38, 0.08)] },
  loaded: { cutoff: 6500, layers: [...marimba(D4, 0, 0.34, 0.26), ...marimba(A4, 0.095, 0.36, 0.3), ...marimba(E5, 0.19, 0.42, 0.5)] },
  undo: { cutoff: 4500, layers: [...marimba(E5, 0, 0.36, 0.1), ...marimba(B4, 0.065, 0.42, 0.16)] },

  select: { cutoff: 6500, layers: [...wood(880, 0, 0.4, 0.04), ...droplet(980, 1300, 0.012, 0.2, 0.05)] },
  increase: { cutoff: 5000, jitter: 0.015, layers: droplet(480, 820, 0, 0.45, 0.055) },
  decrease: { cutoff: 4000, jitter: 0.015, layers: droplet(760, 430, 0, 0.45, 0.055) },
  limit: { cutoff: 2800, layers: [...wood(300, 0, 0.45, 0.05), ...wood(280, 0.075, 0.4, 0.06)] },
  reorder: { cutoff: 5500, layers: [...wood(560, 0, 0.36, 0.04), rustle(1800, 2800, 0.16, 0.015, 0.04, 0.02), ...wood(740, 0.07, 0.4, 0.05)] },

  stamp: { cutoff: 4500, layers: [...wood(620, 0, 0.28, 0.035), knock(1300, 0.5, 0.03), ...wood(260, 0.022, 0.55, 0.11), rustle(2200, 1100, 0.14, 0.012, 0.06, 0.17)] },
  reject: { cutoff: 4000, layers: [...marimba(D5, 0, 0.36, 0.15), ...marimba(B4, 0.11, 0.4, 0.18), ...wood(E4, 0.23, 0.42, 0.18)] },
  pageTurn: { cutoff: 6000, layers: [rustle(1200, 4200, 0.45, 0.04, 0.08), rustle(3600, 1300, 0.36, 0.01, 0.08, 0.12)] },
  attach: { cutoff: 5500, layers: [...wood(980, 0, 0.32, 0.025), ...wood(390, 0.07, 0.46, 0.07)] },
  send: { cutoff: 6000, layers: [rustle(900, 3800, 0.4, 0.05, 0.12), ...droplet(480, 1250, 0.05, 0.32, 0.14)] },

  shutter: { cutoff: 7500, layers: [...wood(1150, 0, 0.42, 0.025), rustle(2600, 3400, 0.2, 0.01, 0.03, 0.025), ...wood(820, 0.08, 0.36, 0.035)] },
  recordStart: { cutoff: 6000, layers: [...marimba(G4, 0, 0.36, 0.12), ...marimba(D5, 0.1, 0.44, 0.3)] },
  recordStop: { cutoff: 5000, layers: [...marimba(D5, 0, 0.36, 0.12), ...marimba(G4, 0.1, 0.44, 0.3)] },
  timerTick: { cutoff: 5000, layers: wood(1020, 0, 0.42, 0.03) },
  timerEnd: { cutoff: 6000, layers: [...marimba(D5, 0, 0.4, 0.12), ...marimba(D5, 0.13, 0.4, 0.12), ...marimba(G5, 0.26, 0.44, 0.45)] },

  startup: {
    cutoff: 6500,
    layers: [
      rustle(500, 2200, 0.1, 0.2, 0.3),
      ...marimba(G3, 0.02, 0.36, 0.8),
      ...marimba(D4, 0.14, 0.34, 0.7),
      ...marimba(A4, 0.28, 0.34, 0.7),
      ...marimba(B4, 0.42, 0.34, 0.7),
      ...marimba(G5, 0.58, 0.38, 0.9),
    ],
  },
  shutdown: { cutoff: 5000, layers: [...marimba(G5, 0, 0.34, 0.3), ...marimba(D5, 0.14, 0.36, 0.36), ...marimba(G4, 0.3, 0.42, 0.6)] },
  connect: { cutoff: 5500, layers: [...wood(G4, 0, 0.36, 0.05), ...marimba(D5, 0.065, 0.36, 0.1), ...droplet(780, 1350, 0.13, 0.3, 0.1)] },
  disconnect: { cutoff: 4500, layers: [...droplet(1250, 760, 0, 0.3, 0.07), ...marimba(D5, 0.07, 0.34, 0.1), ...wood(G4, 0.14, 0.42, 0.09)] },
  lock: { cutoff: 4500, layers: [...wood(620, 0, 0.4, 0.04), ...wood(340, 0.07, 0.48, 0.07)] },
  unlock: { cutoff: 5500, layers: [...wood(400, 0, 0.4, 0.045), ...wood(660, 0.065, 0.36, 0.05), ...droplet(720, 1250, 0.09, 0.26, 0.1)] },
  refresh: { cutoff: 5500, layers: [rustle(800, 2800, 0.38, 0.05, 0.08), rustle(2800, 900, 0.32, 0.02, 0.09, 0.12), ...marimba(D6, 0.2, 0.16, 0.12)] },

  favorite: { cutoff: 6500, layers: [...droplet(560, 1180, 0, 0.42, 0.09), ...marimba(B5, 0.07, 0.36, 0.2)] },
  payment: { cutoff: 7000, layers: [...wood(1320, 0, 0.3, 0.04), ...wood(1320, 0.05, 0.24, 0.04), ...marimba(G5, 0.11, 0.42, 0.42), ...marimba(B5, 0.11, 0.24, 0.4)] },
  levelUp: {
    cutoff: 7000,
    layers: [
      ...marimba(D4, 0, 0.36, 0.16),
      ...marimba(G4, 0.07, 0.36, 0.16),
      ...marimba(B4, 0.14, 0.36, 0.18),
      ...marimba(D5, 0.21, 0.38, 0.2),
      ...marimba(B4, 0.31, 0.3, 0.12),
      ...marimba(G5, 0.39, 0.44, 0.8),
      ...marimba(D5, 0.39, 0.26, 0.7),
      ...droplet(900, 1700, 0.5, 0.14, 0.14),
    ],
  },

  callIncoming: { cutoff: 6500, layers: [0, 0.64].flatMap((at) => [...marimba(G5, at, 0.4, 0.14), ...marimba(D5, at + 0.1, 0.36, 0.14), ...marimba(G5, at + 0.2, 0.4, 0.14), ...marimba(B5, at + 0.3, 0.4, 0.26)]) },
  callEnd: { cutoff: 4500, layers: [...marimba(A5, 0, 0.38, 0.12), ...marimba(E5, 0.11, 0.38, 0.14), ...marimba(A4, 0.22, 0.44, 0.28)] },
  voiceStart: { cutoff: 6000, layers: [...droplet(620, 1180, 0, 0.4, 0.09), ...marimba(D6, 0.08, 0.34, 0.18)] },
  voiceStop: { cutoff: 4800, layers: [...marimba(D6, 0, 0.32, 0.08), ...droplet(1100, 540, 0.06, 0.4, 0.12)] },
  mute: { cutoff: 2600, layers: [...wood(430, 0, 0.42, 0.045), rustle(1300, 500, 0.34, 0.006, 0.06, 0.01)] },
  unmute: { cutoff: 5500, layers: [rustle(700, 2000, 0.26, 0.02, 0.04), ...droplet(380, 1020, 0.015, 0.42, 0.09)] },
  correct: { cutoff: 7000, layers: [...marimba(B5, 0, 0.38, 0.12), ...marimba(G5, 0.1, 0.38, 0.14), ...marimba(B5, 0.23, 0.38, 0.12), ...marimba(G5, 0.33, 0.44, 0.42)] },
  incorrect: { cutoff: 2800, layers: [...wood(350, 0, 0.45, 0.1), ...wood(330, 0.14, 0.45, 0.1), ...wood(247, 0.28, 0.5, 0.2)] },
  cartAdd: { cutoff: 5500, layers: [rustle(1700, 900, 0.24, 0.01, 0.05), ...wood(420, 0.045, 0.42, 0.06), ...marimba(A5, 0.11, 0.32, 0.13)] },
  cartRemove: { cutoff: 4500, layers: [...wood(700, 0, 0.36, 0.035), rustle(1000, 2000, 0.26, 0.02, 0.05, 0.03), ...wood(330, 0.095, 0.4, 0.06)] },
  zoomIn: { cutoff: 5500, layers: [...droplet(400, 760, 0, 0.36, 0.06), ...droplet(640, 1240, 0.045, 0.4, 0.08)] },
  zoomOut: { cutoff: 4500, layers: [...droplet(1200, 660, 0, 0.36, 0.06), ...droplet(720, 370, 0.045, 0.42, 0.08)] },
  expand: { cutoff: 5500, layers: [...wood(490, 0, 0.38, 0.035), ...wood(735, 0.045, 0.42, 0.055)] },
  collapse: { cutoff: 4200, layers: [...wood(735, 0, 0.36, 0.03), ...wood(440, 0.045, 0.44, 0.055)] },
};
