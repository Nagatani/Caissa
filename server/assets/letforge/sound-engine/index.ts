import type { SoundId, ThemeName } from './catalog';
import { SoundEngine } from './engine';

export { CATEGORIES, isSoundId, isThemeName, SOUND_IDS, SOUNDS, THEMES } from './catalog';
export type { CategoryId, SoundId, ThemeName } from './catalog';
export { SoundEngine } from './engine';
export type { SoundEngineEvents, SoundEngineOptions } from './engine';
export { DEFAULT_TWEAK, isDefaultTweak, sanitizeTweak, TWEAK_RANGES } from './params';
export { parsePreset } from './preset';
export type { Preset, TweakMap } from './preset';
export { renderRecipe, renderWav } from './render';
export { baseFrequency, resolveRecipe } from './resolve';
export { scheduleRecipe } from './synth';
export { RECIPES } from './themes';
export type { Layer, Recipe, ResolvedRecipe, Tweak } from './types';
export { encodeWav } from './wav';

/** アプリ全体で共有する既定のエンジン */
export const sounds = new SoundEngine();

export const play = (sound: SoundId): boolean => sounds.play(sound);
export const setTheme = (theme: ThemeName): void => sounds.setTheme(theme);
export const setVolume = (volume: number): void => sounds.setVolume(volume);
export const setMuted = (muted: boolean): void => sounds.setMuted(muted);
