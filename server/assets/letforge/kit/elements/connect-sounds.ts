import type { Controller } from '../core/controller';
import type { SoundId } from '../core/engine';
import type { SoundEvent, SoundSetting } from '../core/events';

/** `data-sound="trash"` で音を指定し、`data-sound="none"` で無音にする。 */
const settingOf = (host: Element): SoundSetting | undefined => {
  const value = host.getAttribute('data-sound');
  return value === null ? undefined : value === 'none' ? false : (value as SoundId);
};

const PRESS: Record<string, SoundEvent> = {
  primary: 'press.primary',
  secondary: 'press.secondary',
  outline: 'press.outline',
  ghost: 'press.ghost',
  danger: 'press.danger',
};

/** `tl-change` で鳴らす音。切り替えや増減のように、値で変わるものは関数にする。 */
const CHANGE: Record<string, SoundEvent | ((detail: any) => SoundEvent)> = {
  'tl-switch': ({ checked }) => (checked ? 'toggle.on' : 'toggle.off'),
  'tl-checkbox': ({ checked }) => (checked ? 'check.on' : 'check.off'),
  // 空欄は、どの数よりも小さいとみなす
  'tl-number-input': ({ value, previous }) => ((value ?? -Infinity) > (previous ?? -Infinity) ? 'step.up' : 'step.down'),
  'tl-tabs': 'tab.change',
  'tl-side-nav': 'tab.change',
  'tl-slider': 'slide.change',
  'tl-pin-input': 'slide.change',
  'tl-pagination': 'page.change',
  'tl-data-table': 'page.change',
  'tl-file-upload': 'file.add',
  'tl-select': 'choice.change',
  'tl-combobox': 'choice.change',
  'tl-radio-group': 'choice.change',
  'tl-segmented-control': 'choice.change',
  'tl-tag-input': 'choice.change',
  'tl-calendar': 'choice.change',
  'tl-date-picker': 'choice.change',
  'tl-tree-view': 'choice.change',
};

/** `open` 属性の変化で鳴らす音。 */
const OPEN: Record<string, 'modal' | 'drawer' | 'disclosure'> = {
  'tl-modal': 'modal',
  'tl-confirm-dialog': 'modal',
  'tl-command-palette': 'modal',
  'tl-drawer': 'drawer',
  'tl-popover': 'disclosure',
  'tl-menu': 'disclosure',
};

/** `tl-*` 要素の操作に音を付ける。イベントを root で受けるので、あとから増えた要素にも効く。 */
export function connectSounds(root: Document | HTMLElement, { emit, play }: Controller): () => void {
  const abort = new AbortController();
  const listen = (type: string, handler: (event: CustomEvent, host: Element) => void) =>
    root.addEventListener(
      type,
      (event) => {
        if (!event.defaultPrevented && event.target instanceof Element) handler(event as CustomEvent, event.target);
      },
      { signal: abort.signal },
    );

  // preventDefault() はリンクやフォームでも普通に使われるので、クリックでは取り消しとみなさない
  root.addEventListener(
    'click',
    (event) => {
      const host = event.target instanceof Element ? event.target.closest('tl-button, [data-sound]') : null;
      if (!host) return;
      const setting = settingOf(host);
      if (host.localName === 'tl-button') {
        emit(PRESS[host.getAttribute('variant') ?? 'primary'] ?? 'press.primary', setting);
      } else if (setting && !host.localName.startsWith('tl-')) {
        play(setting);
      }
    },
    { signal: abort.signal },
  );

  listen('tl-change', ({ detail }, host) => {
    const event = CHANGE[host.localName];
    if (event) emit(typeof event === 'function' ? event(detail) : event, settingOf(host));
  });
  listen('tl-toggle', ({ detail }, host) => {
    emit(detail.open ? 'section.open' : 'section.close', settingOf(host.closest('[data-sound]') ?? host));
  });
  listen('tl-close', (_event, host) => {
    if (host.localName === 'tl-alert' || host.localName === 'tl-banner') emit('alert.close', settingOf(host));
  });

  listen('tl-select', (_event, host) => {
    if (host.localName === 'tl-menu') emit('menu.select', settingOf(host));
    if (host.localName === 'tl-stepper') emit('tab.change', settingOf(host));
  });
  listen('tl-sort', (_event, host) => emit('sort.change', settingOf(host)));
  listen('tl-remove', (_event, host) => emit('item.remove', settingOf(host)));
  listen('tl-reject', (_event, host) => emit('toast.danger', settingOf(host)));
  listen('tl-toast', ({ detail }, host) => emit(`toast.${detail.variant as 'neutral'}`, settingOf(host)));

  // close() による終了ではイベントが起きないため、重ねて出す要素は open 属性の変化で見分ける
  const observer = new MutationObserver((records) => {
    for (const { target, oldValue } of records) {
      const host = target as Element;
      const open = host.hasAttribute('open');
      const kind = OPEN[host.localName];
      if (!kind || open === (oldValue !== null)) continue;
      emit(`${kind}.${open ? 'open' : 'close'}`, settingOf(host));
    }
  });
  observer.observe(root, { subtree: true, attributeFilter: ['open'], attributeOldValue: true });

  return () => {
    abort.abort();
    observer.disconnect();
  };
}
