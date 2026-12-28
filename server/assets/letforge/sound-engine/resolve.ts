import { DEFAULT_TWEAK } from './params';
import type { Layer, Recipe, ResolvedRecipe, ToneLayer, Tweak } from './types';

/** これより速い立ち上がりはクリックノイズになる */
export const MIN_ATTACK = 0.0015;
/** 指数減衰の終点から 0 まで直線で落とす時間 */
export const RELEASE = 0.004;

const MIN_FREQ = 20;
const MAX_FREQ = 20000;
const freq = (hz: number) => Math.min(MAX_FREQ, Math.max(MIN_FREQ, hz));

export const isTone = (layer: Layer): layer is ToneLayer => layer.wave !== 'noise';

export const layerEnd = (layer: Layer): number =>
  (layer.at ?? 0) + (layer.attack ?? MIN_ATTACK) + (layer.hold ?? 0) + layer.decay + RELEASE;

function tweakLayer(layer: Layer, tweak: Readonly<Tweak>, pitch: number): Layer {
  const time = tweak.decay;
  // ノイズは発振周波数を持たないため、音程感を決めるフィルタをピッチとして動かす
  const filterScale = tweak.cutoff * (isTone(layer) ? 1 : pitch);
  const common = {
    at: layer.at ?? 0,
    gain: layer.gain,
    attack: Math.max(MIN_ATTACK, layer.attack ?? MIN_ATTACK),
    hold: (layer.hold ?? 0) * time,
    decay: layer.decay * time,
    ...(layer.filter && {
      filter: {
        ...layer.filter,
        freq: freq(layer.filter.freq * filterScale),
        ...(layer.filter.freqEnd !== undefined && { freqEnd: freq(layer.filter.freqEnd * filterScale) }),
        ...(layer.filter.glide !== undefined && { glide: layer.filter.glide * time }),
      },
    }),
  };
  if (!isTone(layer)) {
    return { ...common, wave: 'noise', ...(layer.rate !== undefined && { rate: layer.rate }) };
  }
  return {
    ...common,
    wave: layer.wave,
    freq: freq(layer.freq * pitch),
    ...(layer.freqEnd !== undefined && { freqEnd: freq(layer.freqEnd * pitch) }),
    ...(layer.glide !== undefined && { glide: layer.glide * time }),
    ...(layer.steps && { steps: layer.steps.map(([at, hz]) => [at * time, freq(hz * pitch)] as const) }),
    ...(layer.fm && {
      fm: { ...layer.fm, ...(layer.fm.decay !== undefined && { decay: layer.fm.decay * time }) },
    }),
  };
}

export interface ResolveOptions {
  tweak?: Readonly<Tweak>;
  /** テーマ間の音量を揃える補正値（levels.ts） */
  level?: number;
  /** ピッチの揺らぎ（倍率） */
  detune?: number;
}

/** レシピに微調整・音量補正・エコーを適用し、発音できる形に展開する */
export function resolveRecipe(recipe: Recipe, options: ResolveOptions = {}): ResolvedRecipe {
  const { tweak = DEFAULT_TWEAK, level = 1, detune = 1 } = options;
  const dry = recipe.layers.map((layer) => tweakLayer(layer, tweak, tweak.pitch * detune));
  const layers = [...dry];
  if (recipe.echo) {
    const { time, count, gain } = recipe.echo;
    for (let i = 1; i <= count; i++) {
      for (const layer of dry) {
        layers.push({ ...layer, at: (layer.at ?? 0) + time * i, gain: layer.gain * gain ** i });
      }
    }
  }
  return {
    gain: level * tweak.volume,
    cutoff: freq(recipe.cutoff * tweak.cutoff),
    layers,
    duration: Math.max(...layers.map(layerEnd)),
  };
}

/** 画面表示用の代表周波数。最初の発振レイヤー、なければ最初のノイズのフィルタ周波数 */
export function baseFrequency(recipe: Recipe): number {
  const tone = recipe.layers.find(isTone);
  return tone?.freq ?? recipe.layers.find((l) => l.filter)?.filter?.freq ?? recipe.cutoff;
}
