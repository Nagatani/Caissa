import type { SoundId } from './engine';

/** 操作と効果音の対応。Provider の `soundMap` で差し替えられる。 */
export const SOUND_EVENTS = {
  'press.primary': 'buttonPrimary',
  'press.secondary': 'buttonSecondary',
  'press.outline': 'buttonSecondary',
  'press.ghost': 'softTap',
  'press.danger': 'buttonPrimary',

  'toggle.on': 'toggleOn',
  'toggle.off': 'toggleOff',
  'check.on': 'checkboxOn',
  'check.off': 'checkboxOff',
  'choice.change': 'select',
  'file.add': 'attach',
  'step.up': 'increase',
  'step.down': 'decrease',
  'slide.change': 'typing',
  'tab.change': 'tabSwitch',
  'page.change': 'swipe',
  'sort.change': 'softTap',
  'disclosure.open': 'popupOpen',
  'disclosure.close': 'popupClose',
  'section.open': 'expand',
  'section.close': 'collapse',

  'modal.open': 'popupOpen',
  'modal.close': 'popupClose',
  'drawer.open': 'drawerOpen',
  'drawer.close': 'drawerClose',
  'alert.close': 'popupClose',

  'menu.select': 'softTap',
  'item.remove': 'trash',
  'toast.neutral': 'message',
  'toast.success': 'success',
  'toast.warning': 'warning',
  'toast.danger': 'error',
} as const satisfies Record<string, SoundId>;

export type SoundEvent = keyof typeof SOUND_EVENTS;

/** 操作ごとの音の差し替え。`null` なら鳴らさない。 */
export type SoundMap = Partial<Record<SoundEvent, SoundId | null>>;

/** 部品ごとの指定。`false` なら鳴らさない。 */
export type SoundSetting = SoundId | false;

const STRONG = 3;
const PRIORITY: Record<string, number> = { press: 0, menu: 1.5, modal: 2, drawer: 2, alert: 2, item: STRONG, toast: STRONG };

/** 部品の `sound` で指定された音の強さ。開閉などの付随する音には勝ち、結果の通知には譲る。 */
export const SPECIFIED = STRONG - 0.5;

/** `play()` で明示された音の強さ。どの操作の音よりも優先する。 */
export const EXPLICIT = STRONG + 1;

/** 同時に起きたとき、どちらの音を残すか。結果を伝える音ほど強い。 */
export const priorityOf = (event: SoundEvent): number => PRIORITY[event.split('.')[0]!] ?? 1;
