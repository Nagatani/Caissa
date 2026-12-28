import { scheduleRecipe } from './synth';
import type { ResolvedRecipe } from './types';
import { encodeWav } from './wav';

/** 最後のフィルタの余韻まで収めるための余白（秒） */
const TAIL = 0.03;

/** 解決済みレシピをモノラルの AudioBuffer にレンダリングする */
export async function renderRecipe(recipe: ResolvedRecipe, sampleRate = 44100): Promise<AudioBuffer> {
  const length = Math.ceil((recipe.duration + TAIL) * sampleRate);
  const ctx = new OfflineAudioContext(1, length, sampleRate);
  scheduleRecipe(ctx, ctx.destination, recipe, 0);
  return ctx.startRendering();
}

export async function renderWav(recipe: ResolvedRecipe, sampleRate = 44100): Promise<Blob> {
  const buffer = await renderRecipe(recipe, sampleRate);
  return new Blob([encodeWav([buffer.getChannelData(0)], sampleRate)], { type: 'audio/wav' });
}
