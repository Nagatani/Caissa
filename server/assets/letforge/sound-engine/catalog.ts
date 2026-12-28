export const THEMES = ['modern', 'organic', 'retro', 'cyberpunk', 'felt', 'mechanical', 'wa', 'crystal', 'vintage', 'dream'] as const;
export type ThemeName = (typeof THEMES)[number];

export const CATEGORIES = [
  { id: 'click', label: 'クリック・タップ' },
  { id: 'toggle', label: 'トグル・スイッチ' },
  { id: 'feedback', label: 'フィードバック' },
  { id: 'notification', label: '通知・アラート' },
  { id: 'transition', label: 'モーダル・遷移' },
  { id: 'drag', label: 'ドラッグ＆ドロップ' },
  { id: 'input', label: '選択・入力' },
  { id: 'document', label: '書類・手続き' },
  { id: 'capture', label: '撮影・計時' },
  { id: 'system', label: '接続・システム' },
  { id: 'call', label: '通話・音声' },
  { id: 'shop', label: '買い物' },
  { id: 'reward', label: 'お祝い・達成' },
  { id: 'misc', label: 'その他' },
] as const;
export type CategoryId = (typeof CATEGORIES)[number]['id'];

/** 音量の目標を決める役割（DESIGN.md §5） */
export type LoudnessRole = 'whisper' | 'frequent' | 'action' | 'notice' | 'triumph';

const define = <const T extends Record<string, { label: string; category: CategoryId; role: LoudnessRole }>>(t: T) => t;

export const SOUNDS = define({
  buttonPrimary: { label: 'プライマリボタン', category: 'click', role: 'action' },
  buttonSecondary: { label: 'セカンダリボタン', category: 'click', role: 'action' },
  softTap: { label: 'ソフトタップ', category: 'click', role: 'frequent' },
  mechKey: { label: 'メカニカルキー', category: 'click', role: 'action' },

  toggleOn: { label: 'スイッチ ON', category: 'toggle', role: 'action' },
  toggleOff: { label: 'スイッチ OFF', category: 'toggle', role: 'action' },
  checkboxOn: { label: 'チェックを入れる', category: 'toggle', role: 'action' },
  checkboxOff: { label: 'チェックを外す', category: 'toggle', role: 'action' },
  tabSwitch: { label: 'タブ切り替え', category: 'toggle', role: 'action' },

  success: { label: '成功', category: 'feedback', role: 'notice' },
  complete: { label: '完了', category: 'feedback', role: 'triumph' },
  warning: { label: '警告', category: 'feedback', role: 'notice' },
  error: { label: 'エラー', category: 'feedback', role: 'notice' },

  message: { label: 'メッセージ受信', category: 'notification', role: 'notice' },
  mention: { label: 'メンション', category: 'notification', role: 'notice' },
  reminder: { label: 'リマインダー', category: 'notification', role: 'notice' },
  badge: { label: 'バッジ点灯', category: 'notification', role: 'action' },

  popupOpen: { label: 'ポップアップを開く', category: 'transition', role: 'action' },
  popupClose: { label: 'ポップアップを閉じる', category: 'transition', role: 'action' },
  drawerOpen: { label: 'ドロワーを開く', category: 'transition', role: 'action' },
  drawerClose: { label: 'ドロワーを閉じる', category: 'transition', role: 'action' },
  swipe: { label: 'スワイプ・ページ送り', category: 'transition', role: 'action' },

  pickup: { label: 'つかむ', category: 'drag', role: 'action' },
  drop: { label: '置く', category: 'drag', role: 'action' },
  snap: { label: '吸着', category: 'drag', role: 'action' },
  trash: { label: 'ゴミ箱へ削除', category: 'drag', role: 'action' },

  hover: { label: 'ホバー', category: 'misc', role: 'whisper' },
  typing: { label: 'タイピング', category: 'misc', role: 'frequent' },
  copy: { label: 'コピー完了', category: 'misc', role: 'action' },
  loaded: { label: 'ローディング完了', category: 'misc', role: 'notice' },
  undo: { label: '元に戻す', category: 'misc', role: 'action' },

  select: { label: '候補を選ぶ', category: 'input', role: 'action' },
  increase: { label: '数を増やす', category: 'input', role: 'frequent' },
  decrease: { label: '数を減らす', category: 'input', role: 'frequent' },
  limit: { label: 'これ以上動かせない', category: 'input', role: 'action' },
  reorder: { label: '並べ替え', category: 'input', role: 'action' },

  stamp: { label: '押印・決裁', category: 'document', role: 'notice' },
  reject: { label: '差し戻し', category: 'document', role: 'notice' },
  pageTurn: { label: '紙をめくる', category: 'document', role: 'action' },
  attach: { label: '添付', category: 'document', role: 'action' },
  send: { label: '送信', category: 'document', role: 'action' },

  shutter: { label: '撮影', category: 'capture', role: 'action' },
  recordStart: { label: '録音・録画の開始', category: 'capture', role: 'notice' },
  recordStop: { label: '録音・録画の停止', category: 'capture', role: 'notice' },
  timerTick: { label: '秒読み', category: 'capture', role: 'frequent' },
  timerEnd: { label: '時間切れ', category: 'capture', role: 'notice' },

  startup: { label: '起動', category: 'system', role: 'triumph' },
  shutdown: { label: '終了', category: 'system', role: 'notice' },
  connect: { label: '接続', category: 'system', role: 'action' },
  disconnect: { label: '切断', category: 'system', role: 'action' },
  lock: { label: 'ロック', category: 'system', role: 'action' },
  unlock: { label: 'ロック解除', category: 'system', role: 'action' },
  refresh: { label: '更新・再読み込み', category: 'system', role: 'action' },

  favorite: { label: 'お気に入り', category: 'reward', role: 'action' },
  payment: { label: '支払い完了', category: 'reward', role: 'notice' },
  levelUp: { label: 'レベルアップ', category: 'reward', role: 'triumph' },

  callIncoming: { label: '着信', category: 'call', role: 'notice' },
  callEnd: { label: '通話の終了', category: 'call', role: 'notice' },
  voiceStart: { label: '音声入力の開始', category: 'call', role: 'action' },
  voiceStop: { label: '音声入力の終了', category: 'call', role: 'action' },
  mute: { label: 'マイクを切る', category: 'call', role: 'action' },
  unmute: { label: 'マイクを入れる', category: 'call', role: 'action' },

  correct: { label: '正解', category: 'feedback', role: 'notice' },
  incorrect: { label: '不正解', category: 'feedback', role: 'notice' },

  cartAdd: { label: 'カートに入れる', category: 'shop', role: 'action' },
  cartRemove: { label: 'カートから出す', category: 'shop', role: 'action' },

  zoomIn: { label: '拡大', category: 'transition', role: 'action' },
  zoomOut: { label: '縮小', category: 'transition', role: 'action' },
  expand: { label: '折りたたみを開く', category: 'transition', role: 'action' },
  collapse: { label: '折りたたみを閉じる', category: 'transition', role: 'action' },
});
export type SoundId = keyof typeof SOUNDS;

export const SOUND_IDS = Object.keys(SOUNDS) as SoundId[];

export const isThemeName = (value: unknown): value is ThemeName => (THEMES as readonly unknown[]).includes(value);

export const isSoundId = (value: unknown): value is SoundId => typeof value === 'string' && Object.hasOwn(SOUNDS, value);
