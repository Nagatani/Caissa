import type { Tweak } from './types';

export const TWEAK_RANGES = {
  pitch: { min: 0.25, max: 4 },
  decay: { min: 0.25, max: 4 },
  cutoff: { min: 0.1, max: 4 },
  volume: { min: 0, max: 2 },
} as const satisfies Record<keyof Tweak, { min: number; max: number }>;

export const TWEAK_KEYS = Object.keys(TWEAK_RANGES) as (keyof Tweak)[];

export const DEFAULT_TWEAK: Readonly<Tweak> = Object.freeze({ pitch: 1, decay: 1, cutoff: 1, volume: 1 });

export const clamp = (value: number, min: number, max: number): number => Math.min(max, Math.max(min, value));

/** 有限の数でなければ `fallback` を返し、数なら範囲内に丸める */
export function toRange(value: unknown, min: number, max: number, fallback: number): number {
  return typeof value === 'number' && Number.isFinite(value) ? clamp(value, min, max) : fallback;
}

/** 任意の入力を安全な `Tweak` に変換する。欠けた項目・不正な項目は `base` の値になる */
export function sanitizeTweak(input: unknown, base: Readonly<Tweak> = DEFAULT_TWEAK): Tweak {
  const source = (typeof input === 'object' && input !== null ? input : {}) as Record<string, unknown>;
  const result = { ...base };
  for (const key of TWEAK_KEYS) {
    const { min, max } = TWEAK_RANGES[key];
    result[key] = toRange(source[key], min, max, base[key]);
  }
  return result;
}

export const isDefaultTweak = (tweak: Readonly<Tweak>): boolean =>
  TWEAK_KEYS.every((key) => Math.abs(tweak[key] - DEFAULT_TWEAK[key]) < 1e-6);
