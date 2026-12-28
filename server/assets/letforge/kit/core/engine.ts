/**
 * Plucklet との接点。効果音の実装を import するのは、このファイルだけにする。
 * 音を使わないプロジェクトでは、CLI が engine.none.ts に差し替える。
 */
import { sounds, THEMES, type SoundId, type ThemeName } from '../../sound-engine/index';

export type { SoundId };
export type SoundTheme = ThemeName;

export interface SoundPort {
  play(sound: SoundId): boolean;
  setTheme(theme: SoundTheme): void;
  setVolume(volume: number): void;
  setMuted(muted: boolean): void;
}

export const SOUND_THEMES: readonly SoundTheme[] = THEMES;
export const engine: SoundPort | null = sounds;
