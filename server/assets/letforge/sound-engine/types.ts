/** 発振器の波形。`pulse25` などの数字はデューティ比（%）。 */
export type Wave = OscillatorType | 'pulse12' | 'pulse25';

export interface LayerFilter {
  type: BiquadFilterType;
  /** 開始周波数（Hz） */
  freq: number;
  /** 終了周波数（Hz）。省略時は一定 */
  freqEnd?: number;
  /** 変化にかける時間（秒）。省略時はレイヤーの長さ */
  glide?: number;
  q?: number;
}

export interface Fm {
  /** 搬送波に対する変調波の周波数比 */
  ratio: number;
  /** 変調指数（開始時） */
  index: number;
  /** 変調指数（終了時）。省略時は 0.01 */
  indexEnd?: number;
  /** 変調の減衰時間（秒）。省略時はレイヤーの長さ */
  decay?: number;
}

interface LayerBase {
  /** ボイス開始からの遅れ（秒） */
  at?: number;
  gain: number;
  /** 立ち上がり（秒）。`MIN_ATTACK` 未満にはならない */
  attack?: number;
  /** ピークを保つ時間（秒） */
  hold?: number;
  /** −60 dB まで減衰する時間（秒） */
  decay: number;
  filter?: LayerFilter;
}

export interface ToneLayer extends LayerBase {
  wave: Wave;
  freq: number;
  /** 指数的に滑る先の周波数（Hz） */
  freqEnd?: number;
  /** ピッチ変化にかける時間（秒）。省略時はレイヤーの長さ */
  glide?: number;
  /** 階段状のピッチ変化。[発音からの秒, Hz] */
  steps?: ReadonlyArray<readonly [number, number]>;
  fm?: Fm;
}

export interface NoiseLayer extends LayerBase {
  wave: 'noise';
  /** サンプル＆ホールドの更新周波数（Hz）。省略時はホワイトノイズ */
  rate?: number;
}

export type Layer = ToneLayer | NoiseLayer;

export interface Echo {
  /** 反復の間隔（秒） */
  time: number;
  /** 反復回数 */
  count: number;
  /** 1 回ごとの音量比 */
  gain: number;
}

/** 効果音 1 つぶんの宣言的な定義 */
export interface Recipe {
  /** ボイス全体のローパス周波数（Hz） */
  cutoff: number;
  layers: readonly Layer[];
  echo?: Echo;
  /** 再生のたびに揺らすピッチ幅（±比率）。連打が機械的に聞こえるのを防ぐ */
  jitter?: number;
}

/** レシピに対する微調整。すべて倍率で、1 が元のまま */
export interface Tweak {
  pitch: number;
  decay: number;
  cutoff: number;
  volume: number;
}

/** 微調整・音量補正・エコーを適用し終えた、そのまま発音できる形 */
export interface ResolvedRecipe {
  gain: number;
  cutoff: number;
  layers: readonly Layer[];
  /** 全体の長さ（秒） */
  duration: number;
}
