import { isSoundId, isThemeName, type SoundId, type ThemeName } from './catalog';
import { isDefaultTweak, sanitizeTweak } from './params';
import type { Tweak } from './types';

export const PRESET_FORMAT = 'plucklet-preset';
export const PRESET_VERSION = 1;

/** テーマ × 効果音ごとの微調整。既定値のものは含まない */
export type TweakMap = Partial<Record<ThemeName, Partial<Record<SoundId, Tweak>>>>;

export interface Preset {
  format: typeof PRESET_FORMAT;
  version: typeof PRESET_VERSION;
  theme: ThemeName;
  tweaks: TweakMap;
}

const isObject = (value: unknown): value is Record<string, unknown> =>
  typeof value === 'object' && value !== null && !Array.isArray(value);

/** 未知のテーマ・効果音を捨て、値を範囲内に丸める */
export function sanitizeTweaks(input: unknown): TweakMap {
  const result: TweakMap = {};
  if (!isObject(input)) return result;
  for (const [theme, sounds] of Object.entries(input)) {
    if (!isThemeName(theme) || !isObject(sounds)) continue;
    for (const [sound, value] of Object.entries(sounds)) {
      if (!isSoundId(sound)) continue;
      const tweak = sanitizeTweak(value);
      if (!isDefaultTweak(tweak)) (result[theme] ??= {})[sound] = tweak;
    }
  }
  return result;
}

export const createPreset = (theme: ThemeName, tweaks: TweakMap): Preset => ({
  format: PRESET_FORMAT,
  version: PRESET_VERSION,
  theme,
  tweaks: sanitizeTweaks(tweaks),
});

/** JSON 文字列またはオブジェクトを検証して `Preset` にする。形式が違えば例外を投げる */
export function parsePreset(input: unknown): Preset {
  let data = input;
  if (typeof input === 'string') {
    try {
      data = JSON.parse(input);
    } catch {
      throw new Error('JSON として読み込めませんでした');
    }
  }
  if (!isObject(data) || data.format !== PRESET_FORMAT) throw new Error('Plucklet のプリセットではありません');
  if (data.version !== PRESET_VERSION) throw new Error(`未対応のプリセットバージョンです: ${String(data.version)}`);
  if (!isThemeName(data.theme)) throw new Error(`未知のテーマです: ${String(data.theme)}`);
  return createPreset(data.theme, sanitizeTweaks(data.tweaks));
}
