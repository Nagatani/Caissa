import { createDispatcher } from './dispatcher';
import { engine as defaultEngine, SOUND_THEMES, type SoundId, type SoundPort, type SoundTheme } from './engine';
import { EXPLICIT, priorityOf, SOUND_EVENTS, SPECIFIED, type SoundEvent, type SoundMap, type SoundSetting } from './events';
import { ICON_VARIANTS, PRESETS, VARIANT_STROKE, type IconStyle, type IconVariant, type PresetName, type UiTheme } from './presets';

export type ModeSetting = 'light' | 'dark' | 'system';

/** 文字の大きさ。部品の高さも一緒に変わる。 */
export const TEXT_SIZES = ['sm', 'md', 'lg', 'xl'] as const;
export type TextSize = (typeof TEXT_SIZES)[number];

/** 利用者が選んだ設定。`ui` `icon` `sound` は、プリセットからの上書き。 */
export interface LetforgeSettings {
  preset: PresetName;
  mode: ModeSetting;
  ui?: UiTheme;
  icon?: Partial<IconStyle>;
  sound?: SoundTheme;
  textSize: TextSize;
  muted: boolean;
  /** 0〜1 */
  volume: number;
}

/** 設定を解決した、実際に使う値。 */
export interface LetforgeTheme {
  preset: PresetName;
  mode: 'light' | 'dark';
  ui: UiTheme;
  icon: IconStyle;
  sound: SoundTheme;
  textSize: TextSize;
  muted: boolean;
  volume: number;
}

export interface Snapshot {
  settings: Readonly<LetforgeSettings>;
  theme: Readonly<LetforgeTheme>;
}

export interface ControllerOptions {
  initial?: Partial<LetforgeSettings>;
  /** 操作ごとの音の差し替え。 */
  soundMap?: SoundMap;
  /** 渡すと、設定を localStorage に保存して次回に引き継ぐ。 */
  storageKey?: string;
  /** 音の実装の差し替え。`null` なら鳴らさない。テスト用。 */
  engine?: SoundPort | null;
}

export interface Controller {
  getSnapshot(): Snapshot;
  /** 接続前の状態。サーバー側での描画に使う。 */
  getInitialSnapshot(): Snapshot;
  subscribe(listener: () => void): () => void;
  /** UI・アイコン・音をまとめて切り替える。個別の上書きは消える。明るさ、文字の大きさ、音量はそのまま。 */
  setPreset(preset: PresetName): void;
  /** 一部だけ変える。上書きをやめるには `undefined` を渡す。 */
  update(patch: Partial<LetforgeSettings>): void;
  toggleMute(): void;
  /** 指定した音を鳴らす。同時に起きた操作の音より優先される。 */
  play(sound: SoundId): void;
  /** 操作に対応する音を鳴らす。 */
  emit(event: SoundEvent, setting?: SoundSetting): void;
  /** 保存済みの設定を読み、要素の属性と音に反映する。戻り値を呼ぶと切り離す。 */
  connect(target?: HTMLElement): () => void;
}

const DEFAULTS: LetforgeSettings = { preset: 'minimal', mode: 'system', textSize: 'md', muted: false, volume: 0.8 };
const MODES: readonly unknown[] = ['light', 'dark', 'system'] satisfies ModeSetting[];

const isObject = (value: unknown): value is Record<string, unknown> => typeof value === 'object' && value !== null;
const isPreset = (value: unknown): value is PresetName => typeof value === 'string' && Object.hasOwn(PRESETS, value);
const isWithin = (value: unknown, min: number, max: number): value is number =>
  typeof value === 'number' && value >= min && value <= max;

/** 保存されていた値など、信頼できない入力から正しい項目だけを取り出す。 */
export function sanitizeSettings(input: unknown): Partial<LetforgeSettings> {
  if (!isObject(input)) return {};
  const result: Partial<LetforgeSettings> = {};
  if (isPreset(input.preset)) result.preset = input.preset;
  if (MODES.includes(input.mode)) result.mode = input.mode as ModeSetting;
  if (isPreset(input.ui)) result.ui = input.ui;
  if ((SOUND_THEMES as readonly unknown[]).includes(input.sound)) result.sound = input.sound as SoundTheme;
  if ((TEXT_SIZES as readonly unknown[]).includes(input.textSize)) result.textSize = input.textSize as TextSize;
  if (typeof input.muted === 'boolean') result.muted = input.muted;
  if (isWithin(input.volume, 0, 1)) result.volume = input.volume;
  if (isObject(input.icon)) {
    const { variant, strokeWidth } = input.icon;
    const icon: Partial<IconStyle> = {};
    if ((ICON_VARIANTS as readonly unknown[]).includes(variant)) icon.variant = variant as IconVariant;
    if (isWithin(strokeWidth, 0.5, 4)) icon.strokeWidth = strokeWidth;
    if (Object.keys(icon).length > 0) result.icon = icon;
  }
  return result;
}

function resolveIcon(base: IconStyle, { variant = base.variant, strokeWidth }: Partial<IconStyle> = {}): IconStyle {
  const standard = variant === base.variant ? undefined : VARIANT_STROKE[variant];
  return { variant, strokeWidth: strokeWidth ?? standard ?? base.strokeWidth };
}

function resolve(settings: LetforgeSettings, systemDark: boolean): LetforgeTheme {
  const preset = PRESETS[settings.preset];
  return {
    preset: settings.preset,
    mode: settings.mode === 'system' ? (systemDark ? 'dark' : 'light') : settings.mode,
    ui: settings.ui ?? preset.ui,
    icon: resolveIcon(preset.icon, settings.icon),
    sound: settings.sound ?? preset.sound,
    textSize: settings.textSize,
    muted: settings.muted,
    volume: settings.volume,
  };
}

function load(key: string): Partial<LetforgeSettings> {
  try {
    return sanitizeSettings(JSON.parse(localStorage.getItem(key) ?? 'null'));
  } catch {
    return {}; // 壊れた値や、保存が禁止された環境
  }
}

function save(key: string, settings: LetforgeSettings) {
  try {
    localStorage.setItem(key, JSON.stringify(settings));
  } catch {
    // 保存できなくても、その場の切り替えは続ける
  }
}

/** テーマの状態を持ち、UI（属性）・アイコン（購読者）・音（エンジン）へ配る。 */
export function createController(options: ControllerOptions = {}): Controller {
  const { soundMap = {}, storageKey, engine = defaultEngine } = options;
  let settings: LetforgeSettings = { ...DEFAULTS, ...options.initial };
  let systemDark = false;
  let target: HTMLElement | undefined;
  let snapshot: Snapshot = { settings, theme: resolve(settings, systemDark) };
  const initialSnapshot = snapshot;
  const listeners = new Set<() => void>();

  const apply = () => {
    if (!target) return;
    const { theme } = snapshot;
    target.dataset.theme = theme.ui;
    target.dataset.mode = theme.mode;
    target.dataset.textSize = theme.textSize;
    engine?.setTheme(theme.sound);
    engine?.setVolume(theme.volume);
    engine?.setMuted(theme.muted);
  };
  const refresh = () => {
    snapshot = { settings, theme: resolve(settings, systemDark) };
    apply();
    for (const listener of listeners) listener();
  };
  const update = (patch: Partial<LetforgeSettings>) => {
    settings = { ...settings, ...patch };
    if (storageKey) save(storageKey, settings);
    refresh();
  };

  const request = createDispatcher((sound) => {
    if (settings.muted) return;
    engine?.setTheme(snapshot.theme.sound);
    engine?.play(sound);
  });

  return {
    getSnapshot: () => snapshot,
    getInitialSnapshot: () => initialSnapshot,
    subscribe(listener) {
      listeners.add(listener);
      return () => listeners.delete(listener);
    },
    update,
    setPreset: (preset) => update({ preset, ui: undefined, icon: undefined, sound: undefined }),
    toggleMute: () => update({ muted: !settings.muted }),
    play: (sound) => request(sound, EXPLICIT),
    emit(event, setting) {
      if (setting === false) return;
      const mapped = soundMap[event];
      const sound = setting ?? (mapped === undefined ? SOUND_EVENTS[event] : mapped);
      const priority = priorityOf(event);
      if (sound !== null) request(sound, setting ? Math.max(priority, SPECIFIED) : priority);
    },
    connect(element = document.documentElement) {
      target = element;
      const saved = storageKey ? load(storageKey) : {};
      // 保存済みの設定があれば初期値とは混ぜない。混ぜると、利用者が消した上書きが初期値から復活する
      settings = { ...(saved.preset ? DEFAULTS : settings), ...saved };
      const media = typeof matchMedia === 'function' ? matchMedia('(prefers-color-scheme: dark)') : undefined;
      const onSystemChange = () => {
        systemDark = media?.matches ?? false;
        refresh();
      };
      onSystemChange();
      media?.addEventListener('change', onSystemChange);
      return () => {
        media?.removeEventListener('change', onSystemChange);
        target = undefined;
      };
    },
  };
}
