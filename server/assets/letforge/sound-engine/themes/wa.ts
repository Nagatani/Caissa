import type { SoundId } from '../catalog';
import type { Layer, NoiseLayer, Recipe, ToneLayer } from '../types';

// Wa: 琴・鼓・木魚・拍子木・鈴。D を主音にした五音音階。明るい音は陽旋法、断る音は陰旋法。

const D4 = 293.66;
const G4 = 392;
const A4 = 440;
const BB4 = 466.16;
const D5 = 587.33;
const EB5 = 622.25;
const E5 = 659.26;
const G5 = 783.99;
const A5 = 880;
const B5 = 987.77;
const D6 = 1174.66;
const E6 = 1318.51;
const G6 = 1567.98;

/** 琴。爪で弾いた瞬間だけ明るく、すぐに丸くなる */
const koto = (freq: number, at: number, gain: number, decay: number): Layer[] => [
  {
    wave: 'sawtooth',
    freq: freq * 1.012,
    freqEnd: freq,
    glide: 0.04,
    at,
    gain: gain * 0.62,
    decay,
    filter: { type: 'lowpass', freq: freq * 7, freqEnd: freq * 1.3, glide: decay * 0.5, q: 0.8 },
  },
  { wave: 'sine', freq: freq * 2.004, at, gain: gain * 0.22, decay: decay * 0.6 },
  { wave: 'noise', at, gain: gain * 0.2, decay: 0.01, filter: { type: 'bandpass', freq: 2600, q: 1.5 } },
];

/** 鼓。打ったあとに調べ緒を締めて、音程がせり上がる */
const tsuzumi = (from: number, to: number, at: number, gain: number, decay: number): Layer[] => [
  { wave: 'sine', freq: from, freqEnd: to, glide: decay * 0.6, at, gain, attack: 0.002, decay },
  { wave: 'sine', freq: from * 1.59, freqEnd: to * 1.59, glide: decay * 0.6, at, gain: gain * 0.35, attack: 0.002, decay: decay * 0.5 },
  { wave: 'noise', at, gain: gain * 0.4, decay: 0.014, filter: { type: 'bandpass', freq: 1500, q: 1 } },
];

/** 木魚。中が空洞の、丸く詰まった響き */
const mokugyo = (freq: number, at: number, gain: number, decay = 0.07): Layer[] => [
  { wave: 'sine', freq: freq * 1.08, freqEnd: freq, glide: 0.02, at, gain, attack: 0.002, decay },
  { wave: 'triangle', freq: freq * 1.52, at, gain: gain * 0.3, attack: 0.002, decay: decay * 0.5 },
  { wave: 'noise', at, gain: gain * 0.25, decay: 0.012, filter: { type: 'bandpass', freq: freq * 2.2, q: 3 } },
];

/** 拍子木。硬い木どうしが打ち合う、乾いた高い音 */
const hyoshigi = (at: number, gain: number, freq = 1560, decay = 0.05): Layer[] => [
  { wave: 'sine', freq, at, gain, decay },
  { wave: 'sine', freq: freq * 1.71, at, gain: gain * 0.4, decay: decay * 0.6 },
  { wave: 'noise', at, gain: gain * 0.5, decay: 0.01, filter: { type: 'bandpass', freq: 2900, q: 2 } },
];

/** 鈴。小さな玉が細かく触れ合う */
const suzu = (at: number, gain: number, decay: number, count = 3): Layer[] =>
  Array.from({ length: count }, (_, i): Layer[] => [
    { wave: 'sine', freq: 2350 + (i % 2) * 190, at: at + i * 0.034, gain: gain * 0.8 ** i, decay },
    { wave: 'sine', freq: 3480 - (i % 2) * 240, at: at + i * 0.034, gain: gain * 0.4 * 0.8 ** i, decay: decay * 0.6 },
  ]).flat();

/** りん（仏具ではなく、卓上の呼び鈴くらいの軽さ） */
const rin = (freq: number, at: number, gain: number, decay: number): ToneLayer[] => [
  { wave: 'sine', freq, at, gain, attack: 0.003, decay },
  { wave: 'sine', freq: freq * 1.006, at, gain: gain * 0.5, attack: 0.003, decay: decay * 0.9 },
  { wave: 'sine', freq: freq * 2.71, at, gain: gain * 0.2, decay: decay * 0.4 },
];

/** 和紙・襖・扇子 */
const washi = (from: number, to: number, gain: number, attack: number, decay: number, at = 0): NoiseLayer => ({
  wave: 'noise',
  at,
  gain,
  attack,
  decay,
  filter: { type: 'bandpass', freq: from, freqEnd: to, q: 1 },
});

export const wa: Record<SoundId, Recipe> = {
  buttonPrimary: { cutoff: 5500, layers: tsuzumi(420, 520, 0, 0.5, 0.08) },
  buttonSecondary: { cutoff: 4500, layers: mokugyo(520, 0, 0.5, 0.06) },
  softTap: { cutoff: 2600, jitter: 0.02, layers: mokugyo(400, 0, 0.45, 0.045) },
  mechKey: { cutoff: 7000, jitter: 0.03, layers: [...hyoshigi(0, 0.36, 1250, 0.02), ...mokugyo(460, 0.03, 0.26, 0.03)] },

  toggleOn: { cutoff: 6000, layers: [...mokugyo(480, 0, 0.36, 0.04), ...koto(A5, 0.055, 0.42, 0.14)] },
  toggleOff: { cutoff: 4500, layers: [...koto(A5, 0, 0.36, 0.06), ...mokugyo(400, 0.06, 0.46, 0.07)] },
  checkboxOn: { cutoff: 6500, layers: [...hyoshigi(0, 0.3, 1320, 0.025), ...koto(D6, 0.018, 0.34, 0.09)] },
  checkboxOff: { cutoff: 4200, layers: [...mokugyo(620, 0, 0.42, 0.045), washi(1600, 800, 0.2, 0.004, 0.04, 0.01)] },
  tabSwitch: { cutoff: 5500, layers: [washi(1200, 2600, 0.3, 0.012, 0.03), ...mokugyo(700, 0.022, 0.4, 0.04)] },

  success: { cutoff: 6500, layers: [...koto(A4, 0, 0.36, 0.28), ...koto(D5, 0.08, 0.36, 0.32), ...koto(A5, 0.16, 0.42, 0.5)] },
  complete: {
    cutoff: 7000,
    layers: [
      ...[D4, G4, A4, D5, E5, G5, A5].flatMap((freq, i) => koto(freq, i * 0.045, 0.26, 0.5)),
      ...koto(D6, 0.36, 0.38, 1),
      ...koto(D5, 0.36, 0.26, 0.9),
      ...suzu(0.4, 0.09, 0.3, 4),
    ],
  },
  warning: { cutoff: 5500, layers: [...hyoshigi(0, 0.4, 1180, 0.07), ...hyoshigi(0.15, 0.44, 1180, 0.12), ...mokugyo(590, 0.15, 0.3, 0.12)] },
  error: { cutoff: 2800, layers: [...koto(BB4, 0, 0.36, 0.16), ...koto(A4 * 0.75, 0.12, 0.42, 0.3), ...tsuzumi(330, 290, 0.12, 0.4, 0.2)] },

  message: { cutoff: 7000, layers: [...rin(A5, 0, 0.36, 0.3), ...rin(D6, 0.12, 0.38, 0.45)] },
  mention: { cutoff: 7500, layers: [...suzu(0, 0.22, 0.12, 3), ...rin(E6, 0.05, 0.4, 0.45)] },
  reminder: { cutoff: 6500, layers: [...rin(G5, 0, 0.42, 0.8), ...rin(D6, 0.05, 0.2, 0.6), ...rin(G5, 0.55, 0.36, 0.9), ...rin(D6, 0.6, 0.16, 0.7)] },
  badge: { cutoff: 7500, layers: suzu(0, 0.36, 0.12, 2) },

  popupOpen: { cutoff: 6000, layers: [washi(700, 2800, 0.4, 0.03, 0.06), ...koto(D5, 0.05, 0.28, 0.1), ...koto(G5, 0.08, 0.26, 0.12)] },
  popupClose: { cutoff: 4800, layers: [washi(2600, 700, 0.4, 0.012, 0.07), ...mokugyo(430, 0.075, 0.34, 0.05)] },
  drawerOpen: { cutoff: 5500, layers: [washi(500, 2000, 0.5, 0.08, 0.13), ...mokugyo(560, 0.18, 0.28, 0.045)] },
  drawerClose: { cutoff: 4000, layers: [washi(1800, 420, 0.5, 0.05, 0.11), ...mokugyo(360, 0.15, 0.5, 0.08)] },
  swipe: { cutoff: 6500, layers: [washi(900, 3800, 0.5, 0.045, 0.08), washi(3000, 2000, 0.16, 0.01, 0.03, 0.08)] },

  pickup: { cutoff: 5000, layers: [washi(900, 1800, 0.34, 0.012, 0.03), ...tsuzumi(340, 760, 0.012, 0.42, 0.09)] },
  drop: { cutoff: 3500, layers: [...tsuzumi(390, 300, 0, 0.5, 0.11), washi(900, 500, 0.3, 0.003, 0.04)] },
  snap: { cutoff: 8000, layers: hyoshigi(0, 0.46, 1760, 0.03) },
  trash: { cutoff: 5000, layers: [washi(3200, 900, 0.44, 0.01, 0.07), washi(2400, 600, 0.4, 0.01, 0.09, 0.08), ...mokugyo(320, 0.18, 0.42, 0.08)] },

  hover: { cutoff: 4500, jitter: 0.015, layers: mokugyo(980, 0, 0.4, 0.024) },
  typing: { cutoff: 5000, jitter: 0.06, layers: mokugyo(640, 0, 0.42, 0.024) },
  copy: { cutoff: 6500, layers: [...hyoshigi(0, 0.32, 1300, 0.025), ...hyoshigi(0.075, 0.38, 1560, 0.04)] },
  loaded: { cutoff: 6500, layers: [...koto(G4, 0, 0.34, 0.3), ...koto(D5, 0.1, 0.34, 0.35), ...koto(E5, 0.2, 0.3, 0.3), ...koto(G5, 0.3, 0.38, 0.55)] },
  undo: { cutoff: 5000, layers: [...koto(G5, 0, 0.36, 0.06), ...koto(E5, 0.05, 0.36, 0.07), ...koto(D5, 0.1, 0.38, 0.12)] },

  select: { cutoff: 7000, layers: [...hyoshigi(0, 0.34, 1480, 0.022), ...mokugyo(740, 0.004, 0.24, 0.035)] },
  increase: { cutoff: 5500, jitter: 0.01, layers: tsuzumi(560, 860, 0, 0.42, 0.05) },
  decrease: { cutoff: 4200, jitter: 0.01, layers: tsuzumi(760, 480, 0, 0.42, 0.05) },
  limit: { cutoff: 2600, layers: [...mokugyo(330, 0, 0.45, 0.045), ...mokugyo(315, 0.08, 0.45, 0.06)] },
  reorder: { cutoff: 5500, layers: [...mokugyo(520, 0, 0.36, 0.035), washi(1200, 2200, 0.2, 0.015, 0.03, 0.02), ...mokugyo(720, 0.075, 0.4, 0.05)] },

  stamp: { cutoff: 4000, layers: [washi(1300, 900, 0.3, 0.004, 0.02), ...tsuzumi(460, 310, 0.03, 0.55, 0.13), washi(600, 450, 0.6, 0.003, 0.05, 0.03), washi(1900, 1200, 0.14, 0.02, 0.06, 0.2)] },
  reject: { cutoff: 4200, layers: [...koto(EB5, 0, 0.36, 0.16), ...koto(D5, 0.12, 0.36, 0.2), ...koto(BB4, 0.24, 0.42, 0.36)] },
  pageTurn: { cutoff: 6000, layers: [washi(1000, 3600, 0.45, 0.06, 0.08), washi(3400, 1100, 0.4, 0.01, 0.1, 0.15)] },
  attach: { cutoff: 5500, layers: [washi(1800, 1400, 0.3, 0.006, 0.03), ...mokugyo(560, 0.03, 0.36, 0.04), ...hyoshigi(0.09, 0.32, 1250, 0.035)] },
  send: { cutoff: 6500, layers: [washi(800, 4000, 0.45, 0.07, 0.12), ...koto(D5, 0.04, 0.2, 0.1), ...koto(A5, 0.11, 0.24, 0.12), ...koto(D6, 0.18, 0.22, 0.18)] },

  shutter: { cutoff: 8000, layers: [...hyoshigi(0, 0.42, 1900, 0.02), washi(2600, 1800, 0.26, 0.01, 0.03, 0.02), ...hyoshigi(0.085, 0.36, 1400, 0.028)] },
  recordStart: { cutoff: 6000, layers: [...hyoshigi(0, 0.42, 1400, 0.06), ...koto(D5, 0.12, 0.36, 0.14), ...koto(A5, 0.19, 0.4, 0.28)] },
  recordStop: { cutoff: 5000, layers: [...koto(A5, 0, 0.36, 0.12), ...koto(D5, 0.08, 0.4, 0.2), ...hyoshigi(0.22, 0.4, 1180, 0.07)] },
  timerTick: { cutoff: 5500, layers: mokugyo(820, 0, 0.42, 0.03) },
  timerEnd: { cutoff: 6500, layers: [0, 0.13, 0.24, 0.33, 0.4, 0.46, 0.51].flatMap((at, i) => hyoshigi(at, 0.24 + i * 0.03, 1400, i === 6 ? 0.2 : 0.05)) },

  startup: {
    cutoff: 6500,
    layers: [
      ...tsuzumi(320, 380, 0, 0.4, 0.2),
      ...koto(D4, 0.18, 0.32, 0.8),
      ...koto(A4, 0.28, 0.32, 0.8),
      ...koto(D5, 0.38, 0.32, 0.8),
      ...koto(E5, 0.48, 0.3, 0.7),
      ...koto(A5, 0.6, 0.38, 1.1),
      ...suzu(0.64, 0.07, 0.3, 4),
    ],
  },
  shutdown: { cutoff: 4800, layers: [...koto(A5, 0, 0.32, 0.3), ...koto(E5, 0.12, 0.32, 0.35), ...koto(D5, 0.24, 0.32, 0.4), ...koto(A4, 0.38, 0.38, 0.7), ...tsuzumi(320, 300, 0.4, 0.3, 0.2)] },
  connect: { cutoff: 6000, layers: [...mokugyo(480, 0, 0.36, 0.04), ...mokugyo(640, 0.06, 0.36, 0.04), ...rin(D6, 0.12, 0.34, 0.2)] },
  disconnect: { cutoff: 4500, layers: [...rin(D6, 0, 0.3, 0.07), ...mokugyo(600, 0.07, 0.36, 0.045), ...mokugyo(420, 0.14, 0.44, 0.08)] },
  lock: { cutoff: 4500, layers: [washi(1200, 700, 0.4, 0.02, 0.04), ...mokugyo(380, 0.06, 0.46, 0.05), ...hyoshigi(0.1, 0.22, 1100, 0.035)] },
  unlock: { cutoff: 6000, layers: [...hyoshigi(0, 0.26, 1150, 0.03), washi(800, 2200, 0.4, 0.03, 0.05, 0.03), ...koto(G5, 0.1, 0.32, 0.14)] },
  refresh: { cutoff: 6000, layers: [washi(700, 2600, 0.4, 0.05, 0.07), washi(2400, 800, 0.34, 0.03, 0.08, 0.12), ...suzu(0.2, 0.13, 0.1, 2)] },

  favorite: { cutoff: 7000, layers: [...koto(E5, 0, 0.32, 0.08), ...koto(B5, 0.055, 0.36, 0.2), ...suzu(0.08, 0.14, 0.14, 2)] },
  payment: { cutoff: 7000, layers: [...suzu(0, 0.24, 0.06, 2), ...koto(G5, 0.09, 0.34, 0.4), ...koto(D6, 0.12, 0.38, 0.5)] },
  levelUp: {
    cutoff: 7500,
    layers: [
      ...tsuzumi(340, 440, 0, 0.36, 0.1),
      ...tsuzumi(400, 540, 0.12, 0.36, 0.1),
      ...[G4, A4, D5, E5, G5, A5].flatMap((freq, i) => koto(freq, 0.24 + i * 0.05, 0.28, 0.35)),
      ...koto(D6, 0.56, 0.36, 0.9),
      ...koto(G6, 0.56, 0.2, 0.8),
      ...koto(G4, 0.56, 0.26, 0.9),
    ],
  },

  callIncoming: { cutoff: 7000, layers: [0, 0.6].flatMap((at) => [...koto(A5, at, 0.34, 0.22), ...koto(D6, at + 0.1, 0.34, 0.22), ...koto(E6, at + 0.2, 0.34, 0.35), ...suzu(at + 0.2, 0.08, 0.14, 3)]) },
  callEnd: { cutoff: 4800, layers: [...rin(G5, 0, 0.36, 0.14), ...rin(D5, 0.13, 0.4, 0.3), ...mokugyo(380, 0.13, 0.3, 0.07)] },
  voiceStart: { cutoff: 6500, layers: [...rin(D5, 0, 0.32, 0.12), ...rin(B5, 0.07, 0.4, 0.28)] },
  voiceStop: { cutoff: 5500, layers: [...rin(B5, 0, 0.36, 0.09), ...rin(D5, 0.07, 0.38, 0.2)] },
  mute: { cutoff: 3000, layers: [washi(1500, 500, 0.36, 0.008, 0.05), ...tsuzumi(480, 330, 0.02, 0.44, 0.07)] },
  unmute: { cutoff: 5000, layers: [washi(600, 1900, 0.32, 0.015, 0.04), ...tsuzumi(400, 700, 0.025, 0.42, 0.09)] },
  correct: { cutoff: 7000, layers: [...rin(E6, 0, 0.36, 0.14), ...rin(A5 * 1.189, 0.11, 0.36, 0.16), ...rin(E6, 0.22, 0.38, 0.2), ...rin(A5 * 1.189, 0.33, 0.4, 0.5)] },
  incorrect: { cutoff: 3200, layers: [...tsuzumi(400, 340, 0, 0.46, 0.13), ...tsuzumi(360, 300, 0.17, 0.5, 0.2), ...koto(EB5 / 2, 0.17, 0.3, 0.26)] },
  cartAdd: { cutoff: 5500, layers: [washi(1800, 900, 0.26, 0.01, 0.05), ...tsuzumi(500, 620, 0.05, 0.4, 0.07), ...koto(A5, 0.11, 0.32, 0.14)] },
  cartRemove: { cutoff: 4500, layers: [...koto(A5, 0, 0.3, 0.05), washi(900, 2000, 0.3, 0.02, 0.05, 0.04), ...mokugyo(480, 0.09, 0.4, 0.06)] },
  zoomIn: { cutoff: 6000, layers: [...koto(D5, 0, 0.32, 0.05), ...koto(E5, 0.03, 0.32, 0.05), ...koto(A5, 0.06, 0.38, 0.09)] },
  zoomOut: { cutoff: 4800, layers: [...koto(A5, 0, 0.32, 0.05), ...koto(E5, 0.03, 0.32, 0.05), ...koto(D5 / 1.335, 0.06, 0.4, 0.1)] },
  expand: { cutoff: 5500, layers: [washi(1000, 1900, 0.36, 0.02, 0.04), ...mokugyo(600, 0.03, 0.34, 0.035), ...mokugyo(800, 0.075, 0.36, 0.045)] },
  collapse: { cutoff: 4200, layers: [washi(1900, 900, 0.36, 0.01, 0.05), ...mokugyo(740, 0.01, 0.34, 0.035), ...mokugyo(500, 0.055, 0.4, 0.05)] },
};
