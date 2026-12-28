import type { SoundId } from '../catalog';
import type { Layer, NoiseLayer, Recipe, ToneLayer } from '../types';

// Vintage: 黒電話・プッシュホン・留守番電話・昭和の家電。小さなスピーカーから出る、帯域の狭い音。

/** プッシュホンの列と行（DTMF） */
const ROW = [697, 770, 852, 941] as const;
const COL = [1209, 1336, 1477] as const;

/** 電子ブザーの音程 */
const G5 = 783.99;
const A5 = 880;
const C6 = 1046.5;
const D6 = 1174.66;
const E6 = 1318.51;
const G6 = 1567.98;
const C7 = 2093;

/** 2 つの純音を同時に鳴らす、プッシュホンの音 */
const dial = (row: number, col: number, at: number, gain: number, hold: number, decay = 0.02): ToneLayer[] => [
  { wave: 'sine', freq: row, at, gain: gain * 0.55, hold, decay },
  { wave: 'sine', freq: col, at, gain: gain * 0.5, hold, decay },
];

/** 圧電ブザー。小さな板が鳴る、平らで少し鼻にかかった音 */
const piezo = (freq: number, at: number, gain: number, hold: number, decay = 0.03): ToneLayer[] => [
  { wave: 'square', freq, at, gain: gain * 0.5, hold, decay, filter: { type: 'bandpass', freq: Math.max(1400, freq * 1.1), q: 1.1 } },
  { wave: 'sine', freq, at, gain: gain * 0.4, hold, decay },
];

/** 継電器（リレー）が切り替わる音 */
const relay = (at: number, gain: number, freq = 1700, decay = 0.012): Layer[] => [
  { wave: 'noise', at, gain, decay, filter: { type: 'bandpass', freq, q: 2.4 } },
  { wave: 'triangle', freq: freq * 0.36, freqEnd: freq * 0.28, at, gain: gain * 0.6, decay: decay * 2 },
];

/** 黒電話の鐘。2 枚の鐘を交互に打つ */
const ring = (at: number, gain: number, count: number, decay = 0.09, step = 0.042): ToneLayer[] =>
  Array.from({ length: count }, (_, i): ToneLayer[] => {
    const freq = i % 2 ? 1230 : 1060;
    const tail = i === count - 1 ? decay * 4 : decay;
    return [
      { wave: 'sine', freq, at: at + i * step, gain, decay: tail },
      { wave: 'sine', freq: freq * 2.63, at: at + i * step, gain: gain * 0.28, decay: tail * 0.5 },
    ];
  }).flat();

/** 台所のタイマーや電子レンジの「チン」 */
const ding = (freq: number, at: number, gain: number, decay: number): ToneLayer[] => [
  { wave: 'sine', freq, at, gain, decay },
  { wave: 'sine', freq: freq * 1.503, at, gain: gain * 0.3, decay: decay * 0.6 },
  { wave: 'sine', freq: freq * 2.63, at, gain: gain * 0.22, decay: decay * 0.35 },
];

/** テープやモーターが回り出す・止まる音 */
const motor = (from: number, to: number, gain: number, attack: number, decay: number, at = 0): ToneLayer => ({
  wave: 'sawtooth',
  freq: from,
  freqEnd: to,
  at,
  gain,
  attack,
  decay,
  filter: { type: 'bandpass', freq: 900, q: 0.9 },
});

/** 受話器やテープのかすれ */
const hiss = (from: number, to: number, gain: number, attack: number, decay: number, at = 0): NoiseLayer => ({
  wave: 'noise',
  at,
  gain,
  attack,
  decay,
  filter: { type: 'bandpass', freq: from, freqEnd: to, q: 1.2 },
});

/** ダイヤルが戻るときの、等間隔の刻み */
const rotary = (count: number, at: number, gain: number, step = 0.036, freq = 1500): Layer[] =>
  Array.from({ length: count }, (_, i) => relay(at + i * step, gain, freq, 0.008)).flat();

export const vintage: Record<SoundId, Recipe> = {
  buttonPrimary: { cutoff: 5000, layers: [...relay(0, 0.2, 1900), ...dial(ROW[1], COL[1], 0.004, 0.45, 0.045)] },
  buttonSecondary: { cutoff: 4500, layers: [...relay(0, 0.2, 1500), ...dial(ROW[0], COL[0], 0.004, 0.45, 0.03)] },
  softTap: { cutoff: 3200, jitter: 0.02, layers: relay(0, 0.45, 1250, 0.014) },
  mechKey: { cutoff: 5500, jitter: 0.03, layers: [...relay(0, 0.5, 2300, 0.01), ...relay(0.05, 0.3, 1500, 0.012)] },

  toggleOn: { cutoff: 5000, layers: [...relay(0, 0.5, 2000), ...piezo(E6, 0.05, 0.32, 0.03, 0.04)] },
  toggleOff: { cutoff: 4200, layers: [...relay(0, 0.5, 1500), ...piezo(G5, 0.05, 0.36, 0.03, 0.04)] },
  checkboxOn: { cutoff: 5500, layers: piezo(G6, 0, 0.42, 0.028, 0.02) },
  checkboxOff: { cutoff: 4500, layers: piezo(C6, 0, 0.42, 0.028, 0.02) },
  tabSwitch: { cutoff: 5000, layers: [...relay(0, 0.45, 2100, 0.01), hiss(1800, 2400, 0.14, 0.01, 0.04, 0.01)] },

  success: { cutoff: 5500, layers: [...piezo(C6, 0, 0.36, 0.07), ...piezo(G6, 0.12, 0.38, 0.13, 0.08)] },
  // 炊き上がりを知らせる、短い電子メロディ
  complete: {
    cutoff: 5500,
    layers: [
      ...([[C6, 0], [E6, 0.11], [G6, 0.22], [E6, 0.33], [G6, 0.44]] as const).flatMap(([freq, at]) => piezo(freq, at, 0.34, 0.07)),
      ...piezo(C7, 0.55, 0.36, 0.26, 0.2),
      ...ding(C6, 0.55, 0.18, 0.7),
    ],
  },
  warning: { cutoff: 4500, layers: [0, 0.12, 0.24].flatMap((at) => piezo(A5, at, 0.4, 0.06, 0.02)) },
  // 話し中の音
  error: { cutoff: 2600, layers: [0, 0.2].flatMap((at): ToneLayer[] => [{ wave: 'square', freq: 400, at, gain: 0.32, hold: 0.11, decay: 0.02 }, { wave: 'sine', freq: 416, at, gain: 0.3, hold: 0.11, decay: 0.02 }]) },

  message: { cutoff: 5500, layers: [...ding(E6, 0, 0.36, 0.22), ...ding(C6, 0.15, 0.4, 0.45)] },
  mention: { cutoff: 5500, layers: [0, 0.075, 0.15].flatMap((at, i) => piezo(i === 2 ? C7 : G6, at, 0.36, 0.04, i === 2 ? 0.12 : 0.02)) },
  reminder: { cutoff: 5500, layers: [...ring(0, 0.3, 7), ...ring(0.55, 0.28, 7)] },
  badge: { cutoff: 5500, layers: ding(G6, 0, 0.42, 0.16) },

  popupOpen: { cutoff: 5000, layers: [...relay(0, 0.35, 1800), motor(180, 420, 0.4, 0.03, 0.09, 0.01)] },
  popupClose: { cutoff: 4200, layers: [motor(400, 170, 0.4, 0.006, 0.09), ...relay(0.085, 0.4, 1400)] },
  drawerOpen: { cutoff: 4500, layers: [motor(120, 260, 0.4, 0.08, 0.13), hiss(900, 2000, 0.4, 0.07, 0.12)] },
  drawerClose: { cutoff: 3800, layers: [motor(260, 120, 0.4, 0.03, 0.14), hiss(1900, 700, 0.4, 0.03, 0.12), ...relay(0.16, 0.5, 1100, 0.02)] },
  swipe: { cutoff: 5500, layers: [hiss(1200, 3000, 0.45, 0.035, 0.07), ...relay(0.075, 0.24, 2000)] },

  // 受話器を上げる・置く
  pickup: { cutoff: 5000, layers: [...relay(0, 0.4, 1500, 0.014), ...relay(0.045, 0.3, 2200, 0.01)] },
  drop: { cutoff: 3600, layers: [...relay(0, 0.55, 1000, 0.032), ...relay(0.05, 0.25, 1500, 0.014)] },
  snap: { cutoff: 5500, layers: relay(0, 0.5, 2600, 0.014) },
  trash: { cutoff: 4500, layers: [hiss(2600, 700, 0.42, 0.01, 0.13), motor(340, 110, 0.34, 0.01, 0.18), ...relay(0.17, 0.5, 1000, 0.026)] },

  hover: { cutoff: 4500, jitter: 0.015, layers: piezo(1480, 0, 0.3, 0.004, 0.018) },
  typing: { cutoff: 5000, jitter: 0.05, layers: relay(0, 0.42, 1850, 0.012) },
  copy: { cutoff: 5000, layers: [...relay(0, 0.3, 1700), ...piezo(D6, 0.03, 0.32, 0.02, 0.015), ...piezo(D6, 0.085, 0.36, 0.03, 0.03)] },
  loaded: { cutoff: 5500, layers: [motor(140, 240, 0.2, 0.06, 0.12), ...ding(C6, 0.15, 0.42, 0.6)] },
  undo: { cutoff: 4500, layers: [motor(520, 260, 0.42, 0.012, 0.12), ...relay(0.11, 0.36, 1600)] },

  select: { cutoff: 5000, layers: dial(ROW[2], COL[2], 0, 0.45, 0.032, 0.014) },
  increase: { cutoff: 5000, layers: [...piezo(C6, 0, 0.36, 0.012, 0.01), ...piezo(E6, 0.026, 0.36, 0.014, 0.016)] },
  decrease: { cutoff: 4500, layers: [...piezo(C6, 0, 0.36, 0.012, 0.01), ...piezo(G5, 0.026, 0.36, 0.014, 0.016)] },
  limit: { cutoff: 2800, layers: [0, 0.075].flatMap((at) => piezo(440, at, 0.42, 0.03, 0.018)) },
  reorder: { cutoff: 5000, layers: [...rotary(2, 0, 0.36, 0.03), ...relay(0.075, 0.42, 2100, 0.014)] },

  stamp: { cutoff: 3800, layers: [...relay(0, 0.3, 1900, 0.01), ...relay(0.03, 0.7, 820, 0.06), motor(240, 180, 0.24, 0.02, 0.07, 0.06), ...relay(0.17, 0.26, 1500)] },
  // ならないほうのブザー
  reject: { cutoff: 3200, layers: [...piezo(E6 / 2, 0, 0.36, 0.09), ...piezo(494, 0.14, 0.36, 0.09), ...piezo(370, 0.28, 0.42, 0.16, 0.06)] },
  pageTurn: { cutoff: 5000, layers: [motor(200, 260, 0.2, 0.02, 0.09), hiss(1300, 3200, 0.42, 0.05, 0.06), hiss(2800, 1300, 0.36, 0.01, 0.07, 0.13)] },
  attach: { cutoff: 5000, layers: [...relay(0, 0.42, 1300, 0.016), motor(260, 330, 0.26, 0.01, 0.05, 0.015), ...relay(0.085, 0.46, 2200, 0.012)] },
  // 短縮ダイヤルが走って、つながる
  send: { cutoff: 5000, layers: [0, 1, 2, 3].flatMap((i) => dial(ROW[(i * 3) % 4]!, COL[(i * 2) % 3]!, i * 0.05, 0.36, 0.028, 0.012)) },

  shutter: { cutoff: 5500, layers: [...relay(0, 0.55, 2700, 0.012), motor(300, 520, 0.24, 0.02, 0.09, 0.03), ...relay(0.075, 0.4, 1900, 0.014)] },
  // 「ピーという発信音のあとに」
  recordStart: { cutoff: 4500, layers: [...relay(0, 0.4, 1400, 0.016), ...piezo(1000, 0.06, 0.38, 0.26, 0.03)] },
  recordStop: { cutoff: 4200, layers: [...piezo(1000, 0, 0.36, 0.05, 0.02), ...piezo(1000, 0.1, 0.36, 0.05, 0.02), ...relay(0.18, 0.55, 1100, 0.026)] },
  timerTick: { cutoff: 5000, layers: [...relay(0, 0.4, 2400, 0.009), ...ding(1900, 0, 0.1, 0.03)] },
  timerEnd: { cutoff: 5500, layers: ring(0, 0.34, 12, 0.08, 0.034) },

  startup: {
    cutoff: 5000,
    layers: [
      ...relay(0, 0.55, 1200, 0.03),
      motor(90, 260, 0.3, 0.2, 0.4, 0.03),
      hiss(700, 1800, 0.16, 0.2, 0.4, 0.05),
      ...piezo(G5, 0.42, 0.32, 0.07),
      ...piezo(C6, 0.54, 0.32, 0.07),
      ...piezo(E6, 0.66, 0.34, 0.2, 0.16),
    ],
  },
  shutdown: { cutoff: 3800, layers: [...piezo(C6, 0, 0.32, 0.06), ...piezo(G5, 0.11, 0.32, 0.08), motor(260, 75, 0.36, 0.02, 0.5, 0.2), ...relay(0.52, 0.5, 1100, 0.03)] },
  connect: { cutoff: 5000, layers: [...relay(0, 0.4, 1500, 0.014), ...dial(440, 480, 0.04, 0.36, 0.05), ...dial(ROW[2], COL[1], 0.13, 0.4, 0.06, 0.05)] },
  disconnect: { cutoff: 4000, layers: [...dial(ROW[1], COL[0], 0, 0.36, 0.04), ...relay(0.085, 0.55, 1000, 0.03), ...relay(0.13, 0.26, 1500)] },
  lock: { cutoff: 4500, layers: [...rotary(3, 0, 0.32, 0.024, 1700), ...relay(0.095, 0.6, 1100, 0.026)] },
  unlock: { cutoff: 5000, layers: [...relay(0, 0.5, 1150, 0.018), ...rotary(3, 0.045, 0.32, 0.024, 2000), ...ding(G6, 0.12, 0.16, 0.12)] },
  refresh: { cutoff: 4800, layers: [...rotary(6, 0, 0.36, 0.032), ...relay(0.21, 0.45, 2000, 0.014)] },

  favorite: { cutoff: 5500, layers: [...ding(C6, 0, 0.34, 0.07), ...ding(G6, 0.07, 0.4, 0.22)] },
  // レジが開く
  payment: { cutoff: 5500, layers: [...relay(0, 0.45, 1300, 0.018), ...relay(0.05, 0.4, 900, 0.024), ...ding(D6, 0.09, 0.4, 0.55), ...ding(D6 * 1.26, 0.09, 0.2, 0.45), motor(200, 150, 0.14, 0.02, 0.1, 0.1)] },
  levelUp: {
    cutoff: 5500,
    layers: [
      ...[G5, C6, E6, G6].flatMap((freq, i) => piezo(freq, i * 0.075, 0.32, 0.045, 0.02)),
      ...piezo(E6, 0.33, 0.32, 0.05, 0.02),
      ...piezo(G6, 0.42, 0.36, 0.26, 0.2),
      ...ring(0.42, 0.14, 9, 0.08, 0.036),
    ],
  },

  callIncoming: { cutoff: 5500, layers: [...ring(0, 0.34, 11, 0.09, 0.04), ...ring(0.72, 0.34, 11, 0.09, 0.04)] },
  callEnd: { cutoff: 3600, layers: [...relay(0, 0.55, 1000, 0.03), ...[0.09, 0.27].flatMap((at) => dial(480, 620, at, 0.4, 0.09, 0.02))] },
  voiceStart: { cutoff: 4500, layers: [...piezo(A5, 0, 0.36, 0.04, 0.02), ...piezo(A5 * 1.5, 0.075, 0.4, 0.08, 0.05)] },
  voiceStop: { cutoff: 4200, layers: [...piezo(A5 * 1.5, 0, 0.36, 0.04, 0.02), ...piezo(A5, 0.075, 0.4, 0.08, 0.05)] },
  mute: { cutoff: 3200, layers: [...relay(0, 0.55, 1350, 0.02), hiss(1700, 600, 0.3, 0.008, 0.06, 0.01)] },
  unmute: { cutoff: 5000, layers: [...relay(0, 0.45, 1750, 0.014), hiss(700, 2300, 0.4, 0.03, 0.06, 0.02)] },
  // クイズ番組の「ピンポン」と「ブー」
  correct: { cutoff: 5500, layers: [...ding(E6, 0, 0.36, 0.14), ...ding(C6, 0.12, 0.36, 0.16), ...ding(E6, 0.26, 0.36, 0.14), ...ding(C6, 0.38, 0.4, 0.6)] },
  incorrect: { cutoff: 2200, layers: [{ wave: 'sawtooth', freq: 155, gain: 0.3, attack: 0.004, hold: 0.3, decay: 0.05 }, { wave: 'square', freq: 311, gain: 0.26, attack: 0.004, hold: 0.3, decay: 0.05 }] },
  // バーコードを読み取る
  cartAdd: { cutoff: 5500, layers: [...piezo(1760, 0, 0.42, 0.05, 0.02), ...relay(0.095, 0.34, 1100, 0.022)] },
  cartRemove: { cutoff: 4200, layers: [...piezo(A5, 0, 0.36, 0.03, 0.015), ...piezo(A5, 0.055, 0.36, 0.03, 0.015), ...relay(0.115, 0.4, 1000, 0.022)] },
  zoomIn: { cutoff: 5000, layers: [motor(300, 640, 0.45, 0.02, 0.12)] },
  zoomOut: { cutoff: 4500, layers: [motor(620, 280, 0.45, 0.01, 0.13)] },
  expand: { cutoff: 5000, layers: [...rotary(2, 0, 0.42, 0.034, 1500), ...piezo(D6, 0.05, 0.16, 0.012, 0.02)] },
  collapse: { cutoff: 4200, layers: [...relay(0, 0.42, 1700, 0.01), ...relay(0.034, 0.46, 1200, 0.018)] },
};
