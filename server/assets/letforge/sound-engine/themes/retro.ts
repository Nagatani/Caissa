import type { SoundId } from '../catalog';
import type { NoiseLayer, Recipe, ToneLayer, Wave } from '../types';

// Retro: パルス波・三角波・粗いノイズ。和音は 1 音源の高速アルペジオで表す。C メジャー。

const C3 = 130.81;
const G3 = 196;
const C4 = 261.63;
const E4 = 329.63;
const FS4 = 369.99;
const G4 = 392;
const A4 = 440;
const C5 = 523.25;
const D5 = 587.33;
const E5 = 659.26;
const G5 = 783.99;
const A5 = 880;
const B5 = 987.77;
const C6 = 1046.5;
const D6 = 1174.66;
const E6 = 1318.51;
const G6 = 1567.98;
const C7 = 2093;

/**
 * 60 fps のおよそ 1 フレーム。当時のゲーム機はこの刻みで音を変えていた。
 * 正確な 1/60 秒はサンプル境界と重なり、丸め誤差で切り替え位置が 1 サンプルずれるので避ける。
 */
const FRAME = 0.01673;

/** `frames` フレームごとに階段状へピッチを切り替える 1 音源 */
const chip = (
  wave: Wave,
  notes: readonly [number, ...number[]],
  frames: number,
  gain: number,
  decay: number,
  at = 0,
): ToneLayer => ({
  wave,
  freq: notes[0],
  at,
  gain,
  hold: (notes.length - 1) * frames * FRAME,
  decay,
  ...(notes.length > 1 && { steps: notes.slice(1).map((hz, i) => [(i + 1) * frames * FRAME, hz] as const) }),
});

/** 連続的なピッチスイープ（スイープユニット風） */
const slide = (wave: Wave, freq: number, freqEnd: number, gain: number, hold: number, decay: number, at = 0): ToneLayer => ({
  wave,
  freq,
  freqEnd,
  at,
  gain,
  hold,
  decay,
});

const noise = (rate: number, gain: number, hold: number, decay: number, at = 0): NoiseLayer => ({
  wave: 'noise',
  rate,
  at,
  gain,
  hold,
  decay,
  // 低音域を削って、ピッチ調整が効く中心を持たせる
  filter: { type: 'bandpass', freq: rate * 0.4, q: 0.5 },
});

export const retro: Record<SoundId, Recipe> = {
  buttonPrimary: { cutoff: 8000, layers: [chip('square', [G5, C6], 1, 0.4, 0.05)] },
  buttonSecondary: { cutoff: 7000, layers: [chip('pulse25', [C5, E5], 1, 0.4, 0.04)] },
  softTap: { cutoff: 4000, jitter: 0.01, layers: [chip('triangle', [C5], 1, 0.5, 0.045)] },
  mechKey: { cutoff: 8000, jitter: 0.02, layers: [noise(9000, 0.35, 0.004, 0.02), chip('square', [G4], 1, 0.25, 0.022)] },

  toggleOn: { cutoff: 8000, layers: [chip('square', [C5, G5, C6], 2, 0.4, 0.06)] },
  toggleOff: { cutoff: 7000, layers: [chip('square', [C6, G5, C5], 2, 0.4, 0.06)] },
  checkboxOn: { cutoff: 8000, layers: [chip('pulse25', [E5, B5], 2, 0.4, 0.07)] },
  checkboxOff: { cutoff: 7000, layers: [chip('pulse25', [B5, E5], 2, 0.4, 0.05)] },
  tabSwitch: { cutoff: 8000, layers: [chip('pulse12', [A5, D6], 1, 0.4, 0.045)] },

  success: { cutoff: 8500, layers: [chip('square', [G5], 1, 0.32, 0.09), chip('square', [C6], 1, 0.36, 0.26, 0.08), chip('triangle', [C5], 1, 0.3, 0.24, 0.08)] },
  complete: {
    cutoff: 9000,
    layers: [
      chip('square', [C5, E5, G5, C6, E6, G6], 4, 0.3, 0.08),
      // 伸ばす音は 3 音の高速アルペジオで和音に聞かせる
      chip('pulse25', [C6, E6, G6, C6, E6, G6, C6, E6, G6, C6, E6, G6, C7], 2, 0.3, 0.32, 0.4),
      chip('triangle', [C4, G4], 12, 0.45, 0.1),
      chip('triangle', [C4], 1, 0.5, 0.6, 0.4),
    ],
  },
  warning: { cutoff: 7000, layers: [chip('pulse25', [A5, E5], 3, 0.38, 0.05), chip('pulse25', [A5, E5], 3, 0.38, 0.09, 0.16)] },
  error: {
    cutoff: 3000,
    layers: [chip('square', [G3], 1, 0.34, 0.1), chip('square', [C3], 5, 0.38, 0.22, 0.11), noise(1800, 0.12, 0.02, 0.1, 0.11)],
  },

  message: { cutoff: 8500, layers: [chip('square', [E6, G6], 4, 0.36, 0.08), chip('square', [E6, C7], 3, 0.3, 0.14, 0.15)] },
  mention: { cutoff: 9000, layers: [chip('square', [B5], 1, 0.36, 0.08), chip('square', [E6], 4, 0.38, 0.32, 0.075)] },
  reminder: {
    cutoff: 8000,
    layers: [
      chip('pulse25', [G5, C6, G5, C6], 3, 0.38, 0.1),
      chip('pulse25', [G5, C6, G5, C6], 3, 0.32, 0.16, 0.36),
      chip('triangle', [C5], 8, 0.3, 0.1),
      chip('triangle', [C5], 8, 0.26, 0.16, 0.36),
    ],
  },
  badge: { cutoff: 9000, layers: [chip('pulse25', [C6, G6], 2, 0.4, 0.1)] },

  popupOpen: { cutoff: 8000, layers: [slide('square', 260, 1040, 0.36, 0.05, 0.08)] },
  popupClose: { cutoff: 6500, layers: [slide('square', 1040, 220, 0.36, 0.05, 0.07)] },
  drawerOpen: { cutoff: 7000, layers: [chip('triangle', [C4, E4, G4, C5, E5], 2, 0.5, 0.07), noise(5000, 0.12, 0.04, 0.1)] },
  drawerClose: { cutoff: 5500, layers: [chip('triangle', [E5, C5, G4, E4, C4], 2, 0.5, 0.07), noise(3500, 0.12, 0.04, 0.1)] },
  swipe: { cutoff: 8000, layers: [noise(6500, 0.3, 0.02, 0.05), noise(11000, 0.3, 0.02, 0.07, 0.04), slide('pulse12', 500, 1200, 0.12, 0.02, 0.08)] },

  pickup: { cutoff: 8000, layers: [slide('pulse25', 420, 940, 0.4, 0.03, 0.05)] },
  drop: { cutoff: 5000, layers: [slide('triangle', 480, 110, 0.55, 0.03, 0.08), noise(3000, 0.18, 0.01, 0.04)] },
  snap: { cutoff: 9000, layers: [chip('square', [C7], 1, 0.3, 0.018), chip('square', [G6], 1, 0.3, 0.035, 0.024)] },
  trash: {
    cutoff: 6000,
    layers: [slide('square', 620, 90, 0.28, 0.08, 0.14), noise(5000, 0.24, 0.05, 0.08), noise(1600, 0.4, 0.04, 0.16, 0.12)],
  },

  hover: { cutoff: 6000, layers: [chip('triangle', [C6], 1, 0.45, 0.025)] },
  typing: { cutoff: 7000, jitter: 0.04, layers: [chip('pulse25', [D5], 1, 0.35, 0.02), noise(7000, 0.12, 0.002, 0.012)] },
  copy: { cutoff: 8500, layers: [chip('square', [E6], 1, 0.34, 0.035), chip('square', [E6, A5 * 2], 1, 0.36, 0.09, 0.07)] },
  loaded: { cutoff: 8500, layers: [chip('square', [G5, A5, C6, D6], 3, 0.34, 0.05), chip('square', [G6], 1, 0.36, 0.24, 0.2), chip('triangle', [G4, A4, C5], 4, 0.4, 0.26)] },
  undo: { cutoff: 7000, layers: [chip('pulse25', [C6, A5, G5, E5], 2, 0.38, 0.06)] },

  select: { cutoff: 8000, layers: [chip('pulse25', [G5, D6], 1, 0.4, 0.05)] },
  increase: { cutoff: 7000, layers: [chip('pulse25', [C5, G5], 1, 0.38, 0.03)] },
  decrease: { cutoff: 6500, layers: [chip('pulse25', [G5, C5], 1, 0.38, 0.03)] },
  limit: { cutoff: 4500, layers: [chip('square', [C4], 2, 0.36, 0.035), chip('square', [C4], 2, 0.36, 0.05, 0.07)] },
  reorder: { cutoff: 7500, layers: [chip('pulse12', [E5, G5], 1, 0.38, 0.03), chip('pulse12', [A5, C6], 1, 0.38, 0.045, 0.06)] },

  stamp: { cutoff: 5500, layers: [slide('triangle', 620, 140, 0.55, 0.03, 0.09), noise(2600, 0.4, 0.02, 0.07), chip('square', [C5, G5], 1, 0.16, 0.06, 0.12)] },
  reject: { cutoff: 5000, layers: [chip('square', [E5], 4, 0.34, 0.05), chip('square', [C5], 4, 0.34, 0.05, 0.11), chip('square', [G4, FS4], 4, 0.36, 0.16, 0.22)] },
  pageTurn: { cutoff: 8000, layers: [noise(5000, 0.3, 0.015, 0.045), noise(9000, 0.34, 0.015, 0.05, 0.05), noise(4000, 0.24, 0.01, 0.05, 0.12)] },
  attach: { cutoff: 7500, layers: [chip('square', [G4], 1, 0.36, 0.03), chip('square', [D5, G5], 1, 0.36, 0.05, 0.06)] },
  send: { cutoff: 8000, layers: [chip('pulse12', [C5, E5, G5, C6, E6, G6], 1, 0.38, 0.07), noise(8000, 0.12, 0.04, 0.1)] },

  shutter: { cutoff: 8500, layers: [noise(11000, 0.42, 0.006, 0.02), chip('square', [C6], 1, 0.14, 0.015), noise(6000, 0.42, 0.01, 0.035, 0.07)] },
  recordStart: { cutoff: 7500, layers: [chip('square', [C5], 1, 0.34, 0.06), chip('square', [G5], 4, 0.36, 0.14, 0.1)] },
  recordStop: { cutoff: 7000, layers: [chip('square', [G5], 1, 0.34, 0.06), chip('square', [C5], 4, 0.36, 0.14, 0.1)] },
  timerTick: { cutoff: 6500, layers: [chip('pulse12', [C6], 1, 0.4, 0.022)] },
  timerEnd: { cutoff: 7500, layers: [chip('pulse25', [A5], 4, 0.36, 0.05), chip('pulse25', [A5], 4, 0.36, 0.05, 0.13), chip('pulse25', [D6, A5, D6, A5, D6], 3, 0.36, 0.2, 0.26)] },

  startup: {
    cutoff: 8500,
    layers: [
      chip('square', [C5, G5, C6, G5], 4, 0.3, 0.06),
      chip('pulse25', [E6, C6, G5, E6, C6, G5, E6, C6, G5, C7], 2, 0.3, 0.4, 0.3),
      chip('triangle', [C4, G4], 8, 0.45, 0.06),
      chip('triangle', [C4], 1, 0.5, 0.6, 0.3),
    ],
  },
  shutdown: { cutoff: 7000, layers: [chip('square', [C6, G5, E5, C5], 5, 0.34, 0.24), chip('triangle', [C5, G4, E4, C4], 5, 0.45, 0.3)] },
  connect: { cutoff: 8000, layers: [chip('square', [C5, C5, G5, G5, E6], 2, 0.36, 0.07)] },
  disconnect: { cutoff: 7000, layers: [chip('square', [E6, E6, G5, G5, C5], 2, 0.36, 0.07)] },
  lock: { cutoff: 6500, layers: [noise(6000, 0.25, 0.004, 0.02), chip('square', [G5], 1, 0.34, 0.025), chip('square', [C5], 2, 0.38, 0.045, 0.06)] },
  unlock: { cutoff: 7500, layers: [noise(6000, 0.22, 0.004, 0.02), chip('square', [C5], 1, 0.34, 0.025), chip('square', [G5, C6], 2, 0.38, 0.07, 0.06)] },
  refresh: { cutoff: 7500, layers: [chip('pulse12', [E5, G5, B5, E5, G5, B5, E6], 2, 0.38, 0.07)] },

  favorite: { cutoff: 8500, layers: [chip('pulse25', [E5, A5, E6], 2, 0.38, 0.05), chip('pulse25', [G6], 1, 0.28, 0.12, 0.11)] },
  payment: { cutoff: 8500, layers: [noise(9000, 0.28, 0.008, 0.03), chip('square', [E6, G6], 3, 0.34, 0.03, 0.05), chip('square', [C7], 1, 0.34, 0.34, 0.16), chip('triangle', [C6], 1, 0.3, 0.24, 0.16)] },
  levelUp: {
    cutoff: 9000,
    layers: [
      chip('square', [C5, E5, G5, C5, E5, G5, C6], 3, 0.3, 0.05),
      chip('square', [D5, G5, B5, D6], 3, 0.3, 0.05, 0.38),
      chip('pulse25', [C6, E6, G6, C6, E6, G6, C6, E6, G6, C7], 2, 0.3, 0.36, 0.6),
      chip('triangle', [C4, C4, G4], 7, 0.45, 0.1),
      chip('triangle', [C4], 1, 0.5, 0.5, 0.6),
    ],
  },

  callIncoming: { cutoff: 7500, layers: [0, 0.62].map((at) => chip('pulse25', [E6, G5, E6, G5, E6, G5, E6, G5, E6], 2, 0.36, 0.07, at)) },
  callEnd: { cutoff: 6000, layers: [chip('square', [E5], 4, 0.34, 0.06), chip('square', [C5], 4, 0.34, 0.06, 0.11), chip('square', [G4], 4, 0.36, 0.16, 0.22), chip('triangle', [G3], 1, 0.3, 0.16, 0.22)] },
  voiceStart: { cutoff: 7500, layers: [chip('triangle', [A4, A5], 3, 0.5, 0.06), chip('pulse12', [E6], 1, 0.34, 0.12, 0.1)] },
  voiceStop: { cutoff: 6500, layers: [chip('pulse12', [E6], 1, 0.34, 0.05), chip('triangle', [A5, A4], 3, 0.5, 0.08, 0.05)] },
  mute: { cutoff: 4500, layers: [slide('triangle', 700, 180, 0.55, 0.03, 0.05), noise(2200, 0.16, 0.01, 0.03, 0.05)] },
  unmute: { cutoff: 7500, layers: [noise(5000, 0.18, 0.004, 0.02), slide('triangle', 260, 1050, 0.55, 0.04, 0.05, 0.015)] },
  correct: { cutoff: 8500, layers: [chip('square', [E6], 1, 0.34, 0.09), chip('square', [C6], 1, 0.34, 0.09, 0.1), chip('square', [E6], 1, 0.34, 0.09, 0.2), chip('square', [C6], 1, 0.36, 0.34, 0.3), chip('triangle', [C5], 1, 0.3, 0.3, 0.3)] },
  incorrect: { cutoff: 3500, layers: [chip('pulse25', [G3 * 1.189, G3, G3 * 1.189, G3, G3 * 1.189, G3, G3], 3, 0.4, 0.08), noise(1500, 0.1, 0.2, 0.08)] },
  cartAdd: { cutoff: 7500, layers: [slide('triangle', 900, 300, 0.5, 0.02, 0.04), chip('square', [A5, D6], 2, 0.34, 0.07, 0.06)] },
  cartRemove: { cutoff: 6500, layers: [chip('square', [D6, A5], 2, 0.34, 0.03), slide('triangle', 460, 170, 0.55, 0.02, 0.05, 0.07)] },
  zoomIn: { cutoff: 8000, layers: [chip('pulse12', [C5, D5, E5, G5, A5, C6], 1, 0.4, 0.04)] },
  zoomOut: { cutoff: 6500, layers: [chip('pulse12', [C6, A5, G5, E5, D5, C5], 1, 0.4, 0.04)] },
  expand: { cutoff: 7000, layers: [chip('triangle', [C5, G5], 2, 0.55, 0.045)] },
  collapse: { cutoff: 6000, layers: [chip('triangle', [G5, C5], 2, 0.55, 0.045)] },
};
