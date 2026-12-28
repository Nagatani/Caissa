import { isSoundId, isThemeName, type SoundId, type ThemeName } from './catalog';
import { LEVELS } from './levels';
import { clamp, DEFAULT_TWEAK, isDefaultTweak, sanitizeTweak, toRange } from './params';
import { createPreset, parsePreset, type Preset, sanitizeTweaks, type TweakMap } from './preset';
import { resolveRecipe } from './resolve';
import { scheduleRecipe, type ScheduledVoice } from './synth';
import { RECIPES } from './themes';
import type { ResolvedRecipe, Tweak } from './types';

/** 同じ音をこれより短い間隔で重ねない（秒） */
const RETRIGGER_GUARD = 0.02;
/**
 * 起動待ちがこれを超えた再生要求は捨てる（ミリ秒）。
 * ユーザー操作のあとなら、待つ原因は Bluetooth などの起動の遅さなので長めに許す。
 */
const STALE_AFTER = { blocked: 300, activated: 1000 };
/**
 * 予約が過去にならないための余裕（秒）。音声は `baseLatency` ぶんずつまとめて計算されるので、実際にはそれも足す。
 * 足りないと音の頭が欠ける。
 */
const LOOKAHEAD = 0.003;
/**
 * 起動直後は音声の時計が数十ミリ秒ぶん一気に進むので、余裕を多めに足す。
 * 急に減らすと続けて鳴らした音が重なるため、`until` 秒にかけて少しずつ 0 にする。
 */
const START_UP = { extra: 0.05, until: 0.2 };

const LIMITER = { threshold: -6, ratio: 20, attack: 0.001, release: 0.08 };
/**
 * DynamicsCompressor は起動直後に音を絞ろうとし、そのままでは最初の 1 音が小さくなる。
 * `until` 秒まではほぼ反応しない設定にして、これを避ける。
 */
const LIMITER_WARM_UP = { attack: 1, release: 0.001, until: 0.5 };
/** 起動した AudioContext の時計が動き出すのを確かめる間隔（ミリ秒） */
const CLOCK_POLL = 5;
// DynamicsCompressor が仕様で自動付加するメイクアップゲイン（ニー 0 のとき）を打ち消す
const LIMITER_MAKEUP = 10 ** ((0.6 * LIMITER.threshold * (1 - 1 / LIMITER.ratio)) / 20);

export interface SoundEngineOptions {
  theme?: ThemeName;
  /** マスター音量（0〜1） */
  volume?: number;
  muted?: boolean;
  /** 同時発音数の上限（1〜64） */
  maxVoices?: number;
}

export interface SoundEngineEvents {
  play: { sound: SoundId; duration: number };
  /** テーマ・音量・ミュート・微調整のいずれかが変わった */
  change: undefined;
}

type Listener<K extends keyof SoundEngineEvents> = (event: SoundEngineEvents[K]) => void;

export class SoundEngine {
  #ctx: AudioContext | null = null;
  #master: GainNode | null = null;
  #output: GainNode | null = null;
  #theme: ThemeName;
  #volume: number;
  #muted: boolean;
  #tweaks: TweakMap = {};
  readonly #maxVoices: number;
  readonly #voices = new Set<ScheduledVoice>();
  readonly #lastPlayed = new Map<SoundId, number>();
  readonly #listeners = {
    play: new Set<Listener<'play'>>(),
    change: new Set<Listener<'change'>>(),
  };

  constructor(options: SoundEngineOptions = {}) {
    this.#theme = isThemeName(options.theme) ? options.theme : 'modern';
    this.#volume = toRange(options.volume, 0, 1, 0.8);
    this.#muted = options.muted ?? false;
    this.#maxVoices = Math.round(toRange(options.maxVoices, 1, 64, 16));
  }

  get theme(): ThemeName {
    return this.#theme;
  }
  get volume(): number {
    return this.#volume;
  }
  get muted(): boolean {
    return this.#muted;
  }
  get activeVoices(): number {
    return this.#voices.size;
  }
  /** 最初の再生まで `null` */
  get context(): AudioContext | null {
    return this.#ctx;
  }

  /** アプリ全体の効果音テイストを切り替える */
  setTheme(theme: ThemeName): void {
    if (!isThemeName(theme)) throw new RangeError(`未知のテーマです: ${String(theme)}`);
    if (theme === this.#theme) return;
    this.#theme = theme;
    this.#emit('change', undefined);
  }

  setVolume(volume: number): void {
    this.#volume = toRange(volume, 0, 1, this.#volume);
    this.#applyMasterGain();
    this.#emit('change', undefined);
  }

  setMuted(muted: boolean): void {
    this.#muted = muted;
    this.#applyMasterGain();
    this.#emit('change', undefined);
  }

  toggleMute(): boolean {
    this.setMuted(!this.#muted);
    return this.#muted;
  }

  getTweak(sound: SoundId, theme: ThemeName = this.#theme): Tweak {
    return { ...(this.#tweaks[theme]?.[sound] ?? DEFAULT_TWEAK) };
  }

  /** 指定した項目だけ更新する。範囲外の値は丸める */
  setTweak(sound: SoundId, tweak: Partial<Tweak>, theme: ThemeName = this.#theme): void {
    const next = sanitizeTweak(tweak, this.getTweak(sound, theme));
    const sounds = { ...this.#tweaks[theme] };
    if (isDefaultTweak(next)) delete sounds[sound];
    else sounds[sound] = next;
    this.#tweaks = { ...this.#tweaks, [theme]: sounds };
    this.#emit('change', undefined);
  }

  resetTweak(sound: SoundId, theme: ThemeName = this.#theme): void {
    this.setTweak(sound, DEFAULT_TWEAK, theme);
  }

  resetAllTweaks(): void {
    this.#tweaks = {};
    this.#emit('change', undefined);
  }

  exportPreset(): Preset {
    return createPreset(this.#theme, this.#tweaks);
  }

  /** プリセット（JSON 文字列またはオブジェクト）を適用する。形式が違えば例外を投げ、現在の設定は変えない */
  importPreset(input: unknown): void {
    const preset = parsePreset(input);
    this.#theme = preset.theme;
    this.#tweaks = sanitizeTweaks(preset.tweaks);
    this.#emit('change', undefined);
  }

  /** 現在の微調整を反映した、発音できる形のレシピを返す */
  resolve(sound: SoundId, theme: ThemeName = this.#theme): ResolvedRecipe {
    return resolveRecipe(RECIPES[theme][sound], {
      tweak: this.getTweak(sound, theme),
      level: LEVELS[theme][sound],
    });
  }

  /**
   * 効果音を鳴らす。UI の処理を止めないよう、再生できない状況でも例外は投げない。
   * 戻り値は再生を受け付けたかどうか。
   */
  play(sound: SoundId): boolean {
    if (!isSoundId(sound) || this.#muted) return false;
    const ctx = this.#ensureContext();
    if (!ctx) return false;
    if (ctx.state === 'running' && ctx.currentTime > 0) return this.#start(ctx, sound);
    void this.#startWhenReady(ctx, sound);
    return true;
  }

  /** 最初のユーザー操作で呼んでおくと、初回再生の遅れがなくなる（任意） */
  async unlock(): Promise<void> {
    const ctx = this.#ensureContext();
    if (ctx && ctx.state !== 'running') await ctx.resume();
  }

  stopAll(): void {
    for (const voice of this.#voices) voice.stop();
    this.#voices.clear();
  }

  /** 出力を観測する AnalyserNode を作る。AudioContext がまだなければ `null` */
  createAnalyser(options?: AnalyserOptions): AnalyserNode | null {
    if (!this.#ctx || !this.#output) return null;
    const analyser = new AnalyserNode(this.#ctx, options);
    this.#output.connect(analyser);
    return analyser;
  }

  on<K extends keyof SoundEngineEvents>(type: K, listener: Listener<K>): () => void {
    const listeners = this.#listeners[type] as Set<Listener<K>>;
    listeners.add(listener);
    return () => listeners.delete(listener);
  }

  /** AudioContext を閉じて資源を解放する。次の `play()` で自動的に作り直される */
  async dispose(): Promise<void> {
    this.stopAll();
    this.#lastPlayed.clear();
    const ctx = this.#ctx;
    this.#ctx = this.#master = this.#output = null;
    if (ctx && ctx.state !== 'closed') await ctx.close();
  }

  #emit<K extends keyof SoundEngineEvents>(type: K, event: SoundEngineEvents[K]): void {
    for (const listener of this.#listeners[type] as Set<Listener<K>>) listener(event);
  }

  async #startWhenReady(ctx: AudioContext, sound: SoundId): Promise<void> {
    const requestedAt = Date.now();
    const limit = globalThis.navigator?.userActivation?.hasBeenActive ? STALE_AFTER.activated : STALE_AFTER.blocked;
    const isFresh = () => Date.now() - requestedAt <= limit;
    try {
      await ctx.resume();
    } catch {
      return;
    }
    // 'running' になっても時計が 0 のうちは、予約した時刻が実際の開始より前になり音の頭が欠ける
    while (ctx.currentTime === 0 && isFresh()) await new Promise((resolve) => setTimeout(resolve, CLOCK_POLL));
    if (isFresh() && !this.#muted) this.#start(ctx, sound);
  }

  #start(ctx: AudioContext, sound: SoundId): boolean {
    // resume() を待つ間に dispose() された場合
    if (ctx !== this.#ctx || !this.#master) return false;
    const now = ctx.currentTime;
    if (now - (this.#lastPlayed.get(sound) ?? -1) < RETRIGGER_GUARD) return false;
    this.#lastPlayed.set(sound, now);

    while (this.#voices.size >= this.#maxVoices) {
      const [oldest] = this.#voices;
      oldest!.stop();
      this.#voices.delete(oldest!);
    }

    const recipe = RECIPES[this.#theme][sound];
    const resolved = resolveRecipe(recipe, {
      tweak: this.getTweak(sound),
      level: LEVELS[this.#theme][sound],
      detune: 1 + (recipe.jitter ?? 0) * (Math.random() * 2 - 1),
    });
    const voice = scheduleRecipe(ctx, this.#master, resolved, now + (ctx.baseLatency || 0) + LOOKAHEAD + START_UP.extra * Math.max(0, 1 - now / START_UP.until), () => this.#voices.delete(voice));
    this.#voices.add(voice);
    this.#emit('play', { sound, duration: resolved.duration });
    return true;
  }

  #ensureContext(): AudioContext | null {
    if (this.#ctx && this.#ctx.state !== 'closed') return this.#ctx;
    if (typeof AudioContext === 'undefined') return null;
    let ctx: AudioContext;
    try {
      ctx = new AudioContext({ latencyHint: 'interactive' });
    } catch {
      return null;
    }
    this.#voices.clear();
    this.#lastPlayed.clear();

    const master = ctx.createGain();
    master.gain.value = this.#masterGain();
    const limiter = ctx.createDynamicsCompressor();
    limiter.threshold.value = LIMITER.threshold;
    limiter.ratio.value = LIMITER.ratio;
    limiter.knee.value = 0;
    limiter.attack.value = LIMITER_WARM_UP.attack;
    limiter.release.value = LIMITER_WARM_UP.release;
    limiter.attack.setValueAtTime(LIMITER.attack, LIMITER_WARM_UP.until);
    limiter.release.setValueAtTime(LIMITER.release, LIMITER_WARM_UP.until);
    const output = ctx.createGain();
    output.gain.value = LIMITER_MAKEUP;
    master.connect(limiter).connect(output).connect(ctx.destination);

    this.#ctx = ctx;
    this.#master = master;
    this.#output = output;
    return ctx;
  }

  #masterGain(): number {
    return this.#muted ? 0 : clamp(this.#volume, 0, 1);
  }

  #applyMasterGain(): void {
    if (this.#ctx && this.#master) {
      this.#master.gain.setTargetAtTime(this.#masterGain(), this.#ctx.currentTime, 0.01);
    }
  }
}
