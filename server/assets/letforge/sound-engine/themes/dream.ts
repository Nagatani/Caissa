import type { SoundId } from '../catalog';
import type { Echo, Layer, NoiseLayer, Recipe, ToneLayer } from '../types';

// Dream: 丸いアナログシンセと、遠くへ消えるこだま。角を立てず、少し揺れる。E♭ メジャー 7 系。

const EB4 = 311.13;
const G4 = 392;
const BB4 = 466.16;
const C5 = 523.25;
const D5 = 587.33;
const EB5 = 622.25;
const F5 = 698.46;
const G5 = 783.99;
const BB5 = 932.33;
const C6 = 1046.5;
const D6 = 1174.66;
const EB6 = 1244.51;
const F6 = 1396.91;
const G6 = 1567.98;

/** わずかに音程をずらした 2 本の三角波。ゆっくり揺れる丸い単音 */
const soft = (freq: number, at: number, gain: number, decay: number, attack = 0.008): ToneLayer[] => [
  { wave: 'triangle', freq: freq * 0.997, at, gain: gain * 0.6, attack, decay },
  { wave: 'triangle', freq: freq * 1.004, at, gain: gain * 0.5, attack, decay: decay * 0.9 },
  { wave: 'sine', freq: freq / 2, at, gain: gain * 0.2, attack, decay: decay * 0.8 },
];

/** フィルタがふわりと開いて閉じる、厚みのあるパッド */
const pad = (freq: number, at: number, gain: number, attack: number, decay: number): ToneLayer[] =>
  [0.994, 1.006].map((ratio) => ({
    wave: 'sawtooth' as const,
    freq: freq * ratio,
    at,
    gain: gain * 0.4,
    attack,
    decay,
    filter: { type: 'lowpass' as const, freq: freq * 5, freqEnd: freq * 1.5, q: 0.7 },
  }));

/** 音程が滑る、泡のような音 */
const bloop = (from: number, to: number, at: number, gain: number, decay: number): ToneLayer => ({
  wave: 'sine',
  freq: from,
  freqEnd: to,
  glide: decay * 0.5,
  at,
  gain,
  attack: 0.005,
  decay,
  fm: { ratio: 1, index: 0.6, decay: decay * 0.5 },
});

/** 息のような、輪郭のないノイズ */
const breath = (from: number, to: number, gain: number, attack: number, decay: number, at = 0): NoiseLayer => ({
  wave: 'noise',
  at,
  gain,
  attack,
  decay,
  filter: { type: 'bandpass', freq: from, freqEnd: to, q: 1.5 },
});

/** 操作音に添える、短いこだま */
const NEAR: Echo = { time: 0.075, count: 2, gain: 0.26 };
/** 結果の音に添える、長いこだま */
const FAR: Echo = { time: 0.17, count: 3, gain: 0.38 };

const chord = (freqs: readonly number[], at: number, gain: number, attack: number, decay: number): Layer[] =>
  freqs.flatMap((freq) => pad(freq, at, gain, attack, decay));

export const dream: Record<SoundId, Recipe> = {
  buttonPrimary: { cutoff: 4000, layers: [bloop(700, 540, 0, 0.45, 0.08), ...soft(EB5, 0, 0.2, 0.07)], echo: NEAR },
  buttonSecondary: { cutoff: 3200, layers: [bloop(540, 430, 0, 0.45, 0.07)], echo: NEAR },
  softTap: { cutoff: 2000, jitter: 0.015, layers: [bloop(430, 400, 0, 0.45, 0.05)] },
  mechKey: { cutoff: 5000, jitter: 0.03, layers: [breath(2100, 1700, 0.6, 0.002, 0.018), bloop(620, 380, 0.004, 0.26, 0.03), breath(1500, 1200, 0.36, 0.002, 0.02, 0.045)] },

  toggleOn: { cutoff: 4500, layers: [bloop(400, 800, 0, 0.42, 0.11)], echo: NEAR },
  toggleOff: { cutoff: 3500, layers: [bloop(760, 370, 0, 0.42, 0.11)], echo: NEAR },
  checkboxOn: { cutoff: 5000, layers: [...soft(BB5, 0, 0.36, 0.05, 0.004), ...soft(EB6, 0.04, 0.34, 0.08, 0.004)] },
  checkboxOff: { cutoff: 3800, layers: [...soft(BB5, 0, 0.36, 0.05, 0.004), ...soft(F5, 0.04, 0.36, 0.07, 0.004)] },
  tabSwitch: { cutoff: 4500, layers: [breath(1200, 2000, 0.3, 0.012, 0.04), ...soft(G5, 0.01, 0.34, 0.06)] },

  success: { cutoff: 5000, layers: [...soft(G5, 0, 0.36, 0.2), ...soft(D6, 0.11, 0.4, 0.32)], echo: FAR },
  complete: {
    cutoff: 5000,
    layers: [...chord([EB4, BB4, G5], 0, 0.3, 0.06, 0.9), ...soft(BB5, 0.1, 0.28, 0.3), ...soft(D6, 0.24, 0.28, 0.35), ...soft(G6, 0.38, 0.3, 0.5)],
    echo: FAR,
  },
  warning: { cutoff: 3800, layers: [...soft(F5, 0, 0.42, 0.13), ...soft(EB5, 0.15, 0.42, 0.13), ...soft(F5, 0.3, 0.38, 0.22)] },
  error: { cutoff: 2200, layers: [...pad(EB4, 0, 0.5, 0.01, 0.18), ...pad(277.18, 0.13, 0.6, 0.012, 0.34), bloop(415, 330, 0.13, 0.26, 0.25)] },

  message: { cutoff: 5000, layers: [bloop(BB5, EB6, 0, 0.36, 0.12), ...soft(G5, 0.11, 0.38, 0.28)], echo: FAR },
  mention: { cutoff: 5500, layers: [bloop(EB6, G6, 0, 0.38, 0.14), bloop(EB6, G6, 0.15, 0.36, 0.24)], echo: FAR },
  reminder: { cutoff: 4500, layers: [...soft(BB5, 0, 0.38, 0.3, 0.02), ...soft(G5, 0.2, 0.36, 0.3, 0.02), ...soft(C6, 0.4, 0.36, 0.5, 0.02)], echo: FAR },
  badge: { cutoff: 5000, layers: [bloop(D6, F6, 0, 0.4, 0.1)], echo: NEAR },

  popupOpen: { cutoff: 4500, layers: [...pad(EB4, 0, 0.36, 0.05, 0.12), bloop(480, 930, 0.02, 0.26, 0.13)] },
  popupClose: { cutoff: 3500, layers: [...pad(EB4, 0, 0.3, 0.008, 0.11), bloop(880, 420, 0, 0.3, 0.11)] },
  drawerOpen: { cutoff: 4200, layers: [breath(500, 1900, 0.55, 0.09, 0.14), ...pad(BB4, 0.02, 0.24, 0.09, 0.13)] },
  drawerClose: { cutoff: 3200, layers: [breath(1800, 420, 0.55, 0.05, 0.16), ...pad(EB4, 0.03, 0.28, 0.05, 0.16)] },
  swipe: { cutoff: 5000, layers: [breath(900, 3000, 0.55, 0.05, 0.1), bloop(520, 900, 0.01, 0.14, 0.12)] },

  pickup: { cutoff: 4200, layers: [bloop(360, 700, 0, 0.45, 0.08)] },
  drop: { cutoff: 2800, layers: [bloop(620, 300, 0, 0.5, 0.12), breath(700, 450, 0.24, 0.004, 0.05)] },
  snap: { cutoff: 5500, layers: [bloop(1500, 1050, 0, 0.42, 0.035), breath(2400, 2000, 0.2, 0.002, 0.014)] },
  trash: { cutoff: 3500, layers: [breath(2200, 500, 0.4, 0.02, 0.2), bloop(700, 210, 0, 0.42, 0.24), bloop(380, 260, 0.17, 0.3, 0.1)] },

  hover: { cutoff: 3800, jitter: 0.015, layers: [bloop(1100, 1180, 0, 0.42, 0.03)] },
  typing: { cutoff: 4000, jitter: 0.06, layers: [bloop(740, 600, 0, 0.36, 0.024), breath(1800, 1500, 0.14, 0.002, 0.014)] },
  copy: { cutoff: 5000, layers: [bloop(800, 860, 0, 0.36, 0.045), bloop(1080, 1160, 0.075, 0.38, 0.06)], echo: NEAR },
  loaded: { cutoff: 4800, layers: [...chord([EB4, BB4], 0, 0.26, 0.1, 0.4), ...soft(F5, 0.08, 0.32, 0.2), ...soft(BB5, 0.2, 0.36, 0.35)], echo: FAR },
  undo: { cutoff: 4000, layers: [bloop(1050, 600, 0, 0.38, 0.08), bloop(700, 420, 0.07, 0.4, 0.1)] },

  select: { cutoff: 5000, layers: [bloop(780, 1180, 0, 0.42, 0.05), ...soft(EB6, 0.022, 0.2, 0.05, 0.003)] },
  increase: { cutoff: 4500, jitter: 0.01, layers: [bloop(520, 800, 0, 0.42, 0.06)] },
  decrease: { cutoff: 3500, jitter: 0.01, layers: [bloop(700, 420, 0, 0.42, 0.06)] },
  limit: { cutoff: 2200, layers: [...pad(330, 0, 0.5, 0.004, 0.05), ...pad(311, 0.085, 0.5, 0.004, 0.07)] },
  reorder: { cutoff: 4500, layers: [bloop(560, 660, 0, 0.36, 0.045), bloop(800, 940, 0.075, 0.38, 0.065)] },

  stamp: { cutoff: 3200, layers: [bloop(620, 230, 0, 0.55, 0.13), breath(800, 500, 0.45, 0.003, 0.05), ...pad(BB4, 0.07, 0.2, 0.03, 0.2)] },
  reject: { cutoff: 3500, layers: [...soft(D5, 0, 0.36, 0.14, 0.012), ...soft(C5, 0.13, 0.36, 0.16, 0.012), ...soft(G4, 0.27, 0.42, 0.36, 0.012)] },
  pageTurn: { cutoff: 5000, layers: [breath(1000, 3000, 0.5, 0.06, 0.08), breath(2600, 900, 0.45, 0.02, 0.11, 0.14)] },
  attach: { cutoff: 4200, layers: [bloop(480, 520, 0, 0.36, 0.04), bloop(1000, 740, 0.07, 0.4, 0.06)] },
  send: { cutoff: 5000, layers: [breath(700, 3000, 0.36, 0.08, 0.15), bloop(420, 1250, 0.02, 0.34, 0.2)], echo: NEAR },

  shutter: { cutoff: 5500, layers: [breath(2600, 1700, 0.6, 0.002, 0.03), bloop(900, 520, 0, 0.22, 0.03), breath(1500, 2300, 0.5, 0.015, 0.04, 0.07)] },
  recordStart: { cutoff: 4500, layers: [...soft(EB5, 0, 0.34, 0.12), ...soft(BB5, 0.12, 0.42, 0.3, 0.02)] },
  recordStop: { cutoff: 3800, layers: [...soft(BB5, 0, 0.34, 0.12), ...soft(EB5, 0.12, 0.42, 0.3, 0.02)] },
  timerTick: { cutoff: 4000, layers: [bloop(940, 640, 0, 0.42, 0.035), breath(1500, 1300, 0.16, 0.002, 0.014)] },
  timerEnd: { cutoff: 4800, layers: [...soft(EB6, 0, 0.36, 0.1), ...soft(BB5, 0.13, 0.36, 0.1), ...soft(EB6, 0.26, 0.36, 0.1), ...soft(BB5, 0.39, 0.4, 0.4)] },

  startup: {
    cutoff: 5000,
    layers: [...chord([EB4, BB4], 0, 0.34, 0.3, 1), ...chord([D5, G5], 0.2, 0.26, 0.3, 1), ...soft(BB5, 0.45, 0.24, 0.4), ...soft(F6, 0.62, 0.24, 0.6)],
    echo: FAR,
  },
  shutdown: { cutoff: 3500, layers: [...chord([G4, D5], 0, 0.34, 0.04, 0.5), ...chord([EB4, BB4], 0.26, 0.4, 0.06, 0.8), bloop(BB5, EB5, 0, 0.2, 0.4)] },
  connect: { cutoff: 4800, layers: [bloop(EB5, F5, 0, 0.36, 0.07), bloop(BB5, C6, 0.085, 0.38, 0.12)], echo: NEAR },
  disconnect: { cutoff: 3600, layers: [bloop(C6, BB5, 0, 0.36, 0.07), bloop(F5, 440, 0.085, 0.4, 0.15)] },
  lock: { cutoff: 3500, layers: [breath(1300, 800, 0.3, 0.003, 0.025), bloop(620, 540, 0, 0.36, 0.045), bloop(430, 350, 0.07, 0.44, 0.075)] },
  unlock: { cutoff: 4500, layers: [bloop(400, 460, 0, 0.36, 0.045), bloop(600, 1000, 0.06, 0.4, 0.1), breath(1200, 2400, 0.16, 0.03, 0.06, 0.06)] },
  refresh: { cutoff: 4500, layers: [bloop(460, 900, 0, 0.34, 0.12), bloop(900, 520, 0.12, 0.3, 0.12), breath(900, 2000, 0.26, 0.08, 0.14)] },

  favorite: { cutoff: 5000, layers: [bloop(520, 1050, 0, 0.42, 0.1), ...soft(G6, 0.08, 0.24, 0.16)], echo: NEAR },
  payment: { cutoff: 5200, layers: [...soft(C6, 0, 0.32, 0.08, 0.004), ...soft(F6, 0.09, 0.38, 0.4, 0.004), ...pad(F5, 0.09, 0.22, 0.03, 0.4)], echo: NEAR },
  levelUp: {
    cutoff: 5500,
    layers: [
      ...[EB5, G5, BB5, D6].flatMap((freq, i) => soft(freq, i * 0.09, 0.3, 0.16)),
      ...chord([EB4, BB4, F5], 0.36, 0.26, 0.04, 0.8),
      ...soft(EB6, 0.36, 0.28, 0.5),
      ...soft(G6, 0.36, 0.24, 0.5),
    ],
    echo: FAR,
  },

  callIncoming: { cutoff: 5000, layers: [0, 0.66].flatMap((at) => [...soft(G5, at, 0.34, 0.16), ...soft(BB5, at + 0.12, 0.34, 0.16), ...soft(F6, at + 0.24, 0.34, 0.26), ...pad(EB4, at, 0.2, 0.05, 0.4)]) },
  callEnd: { cutoff: 3500, layers: [bloop(F5, EB5, 0, 0.38, 0.12), bloop(BB4, 370, 0.14, 0.42, 0.26)] },
  voiceStart: { cutoff: 5000, layers: [...pad(BB4, 0, 0.24, 0.05, 0.16), bloop(BB5, D6, 0.03, 0.38, 0.18)], echo: NEAR },
  voiceStop: { cutoff: 4000, layers: [...pad(BB4, 0, 0.24, 0.01, 0.15), bloop(D6, G5, 0, 0.38, 0.16)] },
  mute: { cutoff: 2400, layers: [bloop(900, 330, 0, 0.45, 0.1)] },
  unmute: { cutoff: 4800, layers: [bloop(330, 1020, 0, 0.42, 0.13), breath(900, 2200, 0.14, 0.03, 0.05)] },
  correct: { cutoff: 5200, layers: [...soft(D6, 0, 0.36, 0.11, 0.004), ...soft(BB5, 0.11, 0.36, 0.13, 0.004), ...soft(D6, 0.24, 0.32, 0.11, 0.004), ...soft(BB5, 0.35, 0.4, 0.42, 0.004)] },
  incorrect: { cutoff: 2400, layers: [...pad(370, 0, 0.5, 0.01, 0.15), ...pad(349, 0.16, 0.5, 0.01, 0.15), ...pad(330, 0.32, 0.55, 0.01, 0.3)] },
  cartAdd: { cutoff: 4800, layers: [bloop(1100, 620, 0, 0.4, 0.07), bloop(760, 960, 0.085, 0.34, 0.09)] },
  cartRemove: { cutoff: 4000, layers: [bloop(620, 1050, 0, 0.38, 0.07), bloop(560, 390, 0.085, 0.38, 0.09)] },
  zoomIn: { cutoff: 5000, layers: [bloop(440, 1100, 0, 0.36, 0.1), bloop(660, 1650, 0, 0.2, 0.1), breath(1000, 2400, 0.14, 0.03, 0.06)] },
  zoomOut: { cutoff: 4000, layers: [bloop(1050, 420, 0, 0.36, 0.1), bloop(1575, 630, 0, 0.2, 0.1), breath(2200, 900, 0.14, 0.01, 0.07)] },
  expand: { cutoff: 4500, layers: [...soft(BB4, 0, 0.34, 0.05, 0.004), ...soft(F5, 0.045, 0.36, 0.08, 0.004)] },
  collapse: { cutoff: 3500, layers: [...soft(F5, 0, 0.34, 0.05, 0.004), ...soft(BB4, 0.045, 0.4, 0.08, 0.004)] },
};
