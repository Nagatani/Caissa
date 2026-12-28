import { readOptions, type ElementOption } from './lib/options';
import { h, patch } from './lib/render';
import { setAttribute, TlFormElement } from './tl-base';

// #region styles: SegmentedControl
const styles = /* css */ `
.tl-segmented-control {
  display: inline-flex;
  align-self: flex-start;
  justify-self: start;
  box-sizing: border-box;
  max-width: 100%;
  border: var(--tl-border-width) solid var(--tl-border-strong);
  border-radius: var(--tl-radius-md);
  background: var(--tl-surface);
  color: var(--tl-text);
  font-family: var(--tl-font);
  font-size: var(--tl-text-md);
}

.tl-segmented-control[data-size='sm'] {
  font-size: var(--tl-text-sm);
}

.tl-segmented-control[data-size='lg'] {
  font-size: var(--tl-text-lg);
}

.tl-segmented-control[data-full-width] {
  display: flex;
  align-self: stretch;
  justify-self: stretch;
}

.tl-segmented-control[data-full-width] .tl-segmented-control__option {
  flex: 1;
}

.tl-segmented-control__option {
  position: relative;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  gap: 0.4em;
  box-sizing: border-box;
  min-height: calc(var(--tl-control-md) - var(--tl-border-width) * 2);
  padding: 0 1em;
  line-height: 1.2;
  text-align: center;
  cursor: pointer;
}

.tl-segmented-control[data-size='sm'] .tl-segmented-control__option {
  min-height: calc(var(--tl-control-sm) - var(--tl-border-width) * 2);
}

.tl-segmented-control[data-size='lg'] .tl-segmented-control__option {
  min-height: calc(var(--tl-control-lg) - var(--tl-border-width) * 2);
}

.tl-segmented-control__option + .tl-segmented-control__option {
  border-inline-start: var(--tl-border-width) solid var(--tl-border-strong);
}

.tl-segmented-control__option:first-child {
  border-start-start-radius: max(0px, calc(var(--tl-radius-md) - var(--tl-border-width)));
  border-end-start-radius: max(0px, calc(var(--tl-radius-md) - var(--tl-border-width)));
}

.tl-segmented-control__option:last-child {
  border-start-end-radius: max(0px, calc(var(--tl-radius-md) - var(--tl-border-width)));
  border-end-end-radius: max(0px, calc(var(--tl-radius-md) - var(--tl-border-width)));
}

.tl-segmented-control__option:hover {
  background: var(--tl-surface-sunken);
}

.tl-segmented-control__option:has(.tl-segmented-control__input:checked) {
  background: var(--tl-accent);
  color: var(--tl-on-accent);
  font-weight: var(--tl-weight-medium);
}

.tl-segmented-control__option:has(.tl-segmented-control__input:focus-visible) {
  z-index: 1;
  outline: var(--tl-focus-width) solid var(--tl-focus);
  outline-offset: 2px;
}

.tl-segmented-control__option:has(.tl-segmented-control__input:disabled) {
  opacity: 0.45;
  cursor: not-allowed;
}

.tl-segmented-control[data-variant='soft'] {
  gap: 2px;
  padding: 2px;
  border: 0;
  background: var(--tl-surface-sunken);
}

.tl-segmented-control[data-variant='soft'] .tl-segmented-control__option:hover {
  background: color-mix(in srgb, var(--tl-text) 7%, transparent);
}

.tl-segmented-control[data-variant='soft'] .tl-segmented-control__option {
  border: 0;
  border-radius: var(--tl-radius-sm);
  color: var(--tl-text-muted);
}

.tl-segmented-control[data-variant='soft'] .tl-segmented-control__option:has(.tl-segmented-control__input:checked) {
  background: var(--tl-selected);
  box-shadow: 0 0 0 var(--tl-border-width) var(--tl-border);
  color: var(--tl-text);
}

/* 見た目からは隠し、フォーカスと読み上げには残す */
.tl-segmented-control__input {
  position: absolute;
  width: 1px;
  height: 1px;
  margin: 0;
  overflow: hidden;
  clip-path: inset(50%);
}
`;
// #endregion

/**
 * ```html
 * <tl-segmented-control label="表示" value="list">
 *   <option value="list">一覧</option>
 *   <option value="card">カード</option>
 * </tl-segmented-control>
 * ```
 *
 * - 選択肢は `<option>` か `options` で渡す。`value` を省くと先頭が選ばれる
 * - スロット：`icon-（選択肢の value）`
 * - イベント：`tl-change`（`detail.value`）
 */
export class TlSegmentedControl extends TlFormElement {
  static override props = { value: '', label: '', name: '', variant: 'solid', size: 'md', fullWidth: false, disabled: false };
  static override data = { options: [] };
  static override styles = `${styles}
:host { display: inline-flex; max-width: 100%; }
:host([full-width]) { display: flex; }
::slotted(svg) { width: 1.15em; height: 1.15em; }`;

  declare value: string;
  declare label: string;
  declare name: string;
  declare variant: 'solid' | 'soft';
  declare size: 'sm' | 'md' | 'lg';
  declare fullWidth: boolean;
  declare options: ElementOption[];
  private initial = '';

  protected template() {
    return '<div class="tl-segmented-control" part="base" role="radiogroup"></div>';
  }

  protected override setup() {
    this.initial = this.value;
    this.watchChildren();
  }

  protected override reset() {
    this.value = this.initial;
  }

  protected update() {
    const options = readOptions(this, this.options);
    const value = this.value || (options[0]?.value ?? '');
    const base = this.$('.tl-segmented-control');
    base.dataset.variant = this.variant;
    base.dataset.size = this.size;
    setAttribute(base, 'data-full-width', this.fullWidth);
    setAttribute(base, 'aria-label', this.label || this.getAttribute('aria-label'));
    patch(base, options.map((option) =>
      h('label', { key: option.value, class: 'tl-segmented-control__option' },
        h('input', {
          type: 'radio', class: 'tl-segmented-control__input', name: 'option', value: option.value,
          checked: option.value === value, disabled: this.isDisabled || option.disabled,
          onchange: () => {
            this.value = option.value;
            this.emit('tl-change', { value: option.value });
          },
        }),
        this.has(`icon-${option.value}`) && h('slot', { name: `icon-${option.value}` }),
        option.label)));
    this.syncValue(value || null, false, base);
  }
}

TlSegmentedControl.define('tl-segmented-control');

declare global {
  interface HTMLElementTagNameMap {
    'tl-segmented-control': TlSegmentedControl;
  }
}
