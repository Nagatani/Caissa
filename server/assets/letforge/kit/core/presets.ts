import type { SoundTheme } from './engine';

export type UiTheme = 'minimal' | 'soft' | 'brutal' | 'formal' | 'classic' | 'cyber' | 'wa' | 'showa';
export type PresetName = UiTheme;

/** アイコンの描き方。`modern` から後ろは、音色に合わせて描いたセット（`showa` は音色 `vintage`、ほかは同じ名前の音色）。 */
export const ICON_VARIANTS = ['outline', 'duotone', 'modern', 'organic', 'retro', 'cyberpunk', 'wa', 'showa'] as const;
export type IconVariant = (typeof ICON_VARIANTS)[number];

/** 描き方だけを変えたときの線幅。ここにないものは、プリセットの線幅を引き継ぐ。`retro`（ドット絵）と `wa`（切り絵）には線がないので使わない。 */
export const VARIANT_STROKE: Partial<Record<IconVariant, number>> = { modern: 1.5, organic: 2.5, cyberpunk: 2, showa: 2.25 };

/**
 * 描き方に合う大きさにする。
 * - `retro` は 16px の倍数にそろえる。1 ドットが整数の画素になり、にじまない
 * - `organic` は筆のゆらぎがつぶれないよう、少し大きくする
 */
export function fitIcon(variant: IconVariant, size: number | string): number | string {
  if (variant === 'retro') {
    return typeof size === 'number' ? Math.max(1, Math.round(size / 16)) * 16 : `max(16px, round(${size}, 16px))`;
  }
  if (variant === 'organic') return typeof size === 'number' ? Math.round(size * 1.2) : `calc(${size} * 1.2)`;
  return size;
}

export interface IconStyle {
  variant: IconVariant;
  /** 24px グリッド基準の線幅。 */
  strokeWidth: number;
}

export interface Preset {
  ui: UiTheme;
  icon: IconStyle;
  sound: SoundTheme;
}

/** 名前ひとつで、UI・アイコン・音の雰囲気が揃う組み合わせ。 */
export const PRESETS: Readonly<Record<PresetName, Preset>> = {
  minimal: { ui: 'minimal', icon: { variant: 'outline', strokeWidth: 1.75 }, sound: 'modern' },
  soft: { ui: 'soft', icon: { variant: 'duotone', strokeWidth: 2 }, sound: 'organic' },
  // 線幅は、描き方だけを線画などに変えたときに使う
  brutal: { ui: 'brutal', icon: { variant: 'retro', strokeWidth: 2.75 }, sound: 'retro' },
  formal: { ui: 'formal', icon: { variant: 'outline', strokeWidth: 1.5 }, sound: 'felt' },
  classic: { ui: 'classic', icon: { variant: 'organic', strokeWidth: 2.5 }, sound: 'mechanical' },
  cyber: { ui: 'cyber', icon: { variant: 'cyberpunk', strokeWidth: 2 }, sound: 'cyberpunk' },
  wa: { ui: 'wa', icon: { variant: 'wa', strokeWidth: 2 }, sound: 'wa' },
  showa: { ui: 'showa', icon: { variant: 'showa', strokeWidth: 2.25 }, sound: 'vintage' },
};

export const PRESET_NAMES = Object.keys(PRESETS) as PresetName[];
