import { isTone, layerEnd, MIN_ATTACK, RELEASE } from './resolve';
import type { Layer, ResolvedRecipe, Wave } from './types';

/** 途中停止のフェード時間（秒） */
const STOP_FADE = 0.01;
const NOISE_SECONDS = 1;

export interface ScheduledVoice {
  readonly endTime: number;
  /** フェードアウトして止める。2 回目以降は何もしない */
  stop(): void;
}

interface ContextCache {
  noise: Map<number, AudioBuffer>;
  waves: Map<number, PeriodicWave>;
}
const caches = new WeakMap<BaseAudioContext, ContextCache>();

function cacheOf(ctx: BaseAudioContext): ContextCache {
  let cache = caches.get(ctx);
  if (!cache) {
    cache = { noise: new Map(), waves: new Map() };
    caches.set(ctx, cache);
  }
  return cache;
}

/** 毎回同じ列になる擬似乱数（xorshift32）でノイズを作る。書き出した音が毎回一致する */
function noiseBuffer(ctx: BaseAudioContext, rate: number): AudioBuffer {
  const { noise } = cacheOf(ctx);
  const cached = noise.get(rate);
  if (cached) return cached;
  const buffer = ctx.createBuffer(1, Math.ceil(ctx.sampleRate * NOISE_SECONDS), ctx.sampleRate);
  const data = buffer.getChannelData(0);
  const hold = rate > 0 ? Math.max(1, Math.round(ctx.sampleRate / rate)) : 1;
  let seed = 0x9e3779b9;
  let value = 0;
  for (let i = 0; i < data.length; i++) {
    if (i % hold === 0) {
      seed ^= seed << 13;
      seed ^= seed >>> 17;
      seed ^= seed << 5;
      value = (seed >>> 0) / 0x80000000 - 1;
    }
    data[i] = value;
  }
  noise.set(rate, buffer);
  return buffer;
}

function pulseWave(ctx: BaseAudioContext, duty: number): PeriodicWave {
  const { waves } = cacheOf(ctx);
  const cached = waves.get(duty);
  if (cached) return cached;
  const real = new Float32Array(64);
  for (let n = 1; n < real.length; n++) real[n] = (2 / (n * Math.PI)) * Math.sin(n * Math.PI * duty);
  const wave = ctx.createPeriodicWave(real, new Float32Array(real.length));
  waves.set(duty, wave);
  return wave;
}

function applyWave(ctx: BaseAudioContext, osc: OscillatorNode, wave: Wave): void {
  if (wave === 'pulse12') osc.setPeriodicWave(pulseWave(ctx, 0.125));
  else if (wave === 'pulse25') osc.setPeriodicWave(pulseWave(ctx, 0.25));
  else osc.type = wave;
}

/** `from` から `to` へ指数的に変化させる */
function sweep(param: AudioParam, from: number, to: number | undefined, start: number, time: number): void {
  param.setValueAtTime(from, start);
  if (to !== undefined) param.exponentialRampToValueAtTime(to, start + time);
}

function scheduleLayer(
  ctx: BaseAudioContext,
  output: AudioNode,
  layer: Layer,
  when: number,
  nodes: AudioNode[],
): AudioScheduledSourceNode[] {
  const start = when + (layer.at ?? 0);
  const attack = layer.attack ?? MIN_ATTACK;
  const hold = layer.hold ?? 0;
  const length = attack + hold + layer.decay;
  const end = when + layerEnd(layer);
  const sources: AudioScheduledSourceNode[] = [];

  let source: AudioScheduledSourceNode;
  if (isTone(layer)) {
    const osc = ctx.createOscillator();
    applyWave(ctx, osc, layer.wave);
    sweep(osc.frequency, layer.freq, layer.freqEnd, start, layer.glide ?? length);
    for (const [at, hz] of layer.steps ?? []) osc.frequency.setValueAtTime(hz, start + at);
    if (layer.fm) {
      const { ratio, index, indexEnd = 0.01, decay = length } = layer.fm;
      const modulator = ctx.createOscillator();
      const depth = ctx.createGain();
      const modFreq = layer.freq * ratio;
      sweep(modulator.frequency, modFreq, layer.freqEnd && layer.freqEnd * ratio, start, layer.glide ?? length);
      sweep(depth.gain, index * modFreq, indexEnd * modFreq, start, decay);
      modulator.connect(depth).connect(osc.frequency);
      nodes.push(modulator, depth);
      sources.push(modulator);
    }
    source = osc;
  } else {
    const noise = ctx.createBufferSource();
    noise.buffer = noiseBuffer(ctx, layer.rate ?? 0);
    noise.loop = true;
    source = noise;
  }
  sources.push(source);
  nodes.push(source);

  let tail: AudioNode = source;
  if (layer.filter) {
    const filter = ctx.createBiquadFilter();
    filter.type = layer.filter.type;
    filter.Q.value = layer.filter.q ?? 0.7;
    sweep(filter.frequency, layer.filter.freq, layer.filter.freqEnd, start, layer.filter.glide ?? length);
    tail = tail.connect(filter);
    nodes.push(filter);
  }

  const envelope = ctx.createGain();
  const { gain } = envelope;
  gain.setValueAtTime(0, start);
  gain.linearRampToValueAtTime(layer.gain, start + attack);
  gain.setValueAtTime(layer.gain, start + attack + hold);
  gain.exponentialRampToValueAtTime(layer.gain * 0.001, start + length);
  gain.linearRampToValueAtTime(0, start + length + RELEASE);
  tail.connect(envelope).connect(output);
  nodes.push(envelope);

  for (const s of sources) {
    s.start(start);
    s.stop(end);
  }
  return sources;
}

/** 解決済みレシピを `when` に発音予約する。鳴り終わると全ノードを切り離し `onEnded` を呼ぶ */
export function scheduleRecipe(
  ctx: BaseAudioContext,
  destination: AudioNode,
  recipe: ResolvedRecipe,
  when: number,
  onEnded?: () => void,
): ScheduledVoice {
  const lowpass = ctx.createBiquadFilter();
  lowpass.type = 'lowpass';
  lowpass.frequency.value = recipe.cutoff;
  const output = ctx.createGain();
  output.gain.value = recipe.gain;
  lowpass.connect(output).connect(destination);

  const nodes: AudioNode[] = [lowpass, output];
  const sources = recipe.layers.flatMap((layer) => scheduleLayer(ctx, lowpass, layer, when, nodes));

  let remaining = sources.length;
  for (const source of sources) {
    source.onended = () => {
      source.onended = null;
      if (--remaining > 0) return;
      for (const node of nodes) node.disconnect();
      onEnded?.();
    };
  }

  let stopped = false;
  return {
    endTime: when + recipe.duration,
    stop() {
      if (stopped) return;
      stopped = true;
      const now = ctx.currentTime;
      output.gain.setValueAtTime(recipe.gain, now);
      output.gain.linearRampToValueAtTime(0, now + STOP_FADE);
      for (const source of sources) source.stop(now + STOP_FADE);
    },
  };
}
