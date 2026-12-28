import { field, fieldAria } from './lib/field';
import { Floating } from './lib/floating';
import { readOptions, type ElementOption } from './lib/options';
import { h, icon, patch } from './lib/render';
import { TlFormElement } from './tl-base';

// #region styles: Field, Select
const styles = /* css */ `
.tl-field {
  display: flex;
  flex-direction: column;
  gap: 0.375rem;
  box-sizing: border-box;
  width: 100%;
  min-width: 0;
  color: var(--tl-text);
  font-family: var(--tl-font);
  font-size: var(--tl-text-sm);
  line-height: var(--tl-leading-normal);
}

.tl-field__label {
  align-self: flex-start;
  font-weight: var(--tl-weight-medium);
}

.tl-field__required {
  margin-inline-start: 0.25em;
  color: var(--tl-danger-text);
}

.tl-field__notes {
  display: flex;
  justify-content: space-between;
  gap: var(--tl-space-3);
}

.tl-field__description,
.tl-field__error {
  margin: 0;
}

.tl-field__description,
.tl-field__aside {
  color: var(--tl-text-muted);
}

.tl-field__aside {
  margin-inline-start: auto;
  font-variant-numeric: tabular-nums;
}

.tl-field__error {
  color: var(--tl-danger-text);
  font-weight: var(--tl-weight-medium);
}

.tl-select {
  display: flex;
  align-items: center;
  gap: var(--tl-space-2);
  box-sizing: border-box;
  width: 100%;
  min-height: var(--tl-control-md);
  margin: 0;
  padding: 0 0.625rem;
  border: var(--tl-border-width) solid var(--tl-border-strong);
  border-radius: var(--tl-radius-md);
  background: var(--tl-surface);
  color: var(--tl-text);
  font-family: var(--tl-font);
  font-size: var(--tl-text-md);
  line-height: var(--tl-leading-snug);
  text-align: start;
  cursor: pointer;
}

.tl-select[data-size='sm'] {
  min-height: var(--tl-control-sm);
  padding: 0 var(--tl-space-2);
  font-size: var(--tl-text-sm);
}

.tl-select[data-size='lg'] {
  min-height: var(--tl-control-lg);
  padding: 0 0.875rem;
  font-size: var(--tl-text-lg);
}

.tl-select[data-variant='filled'] {
  background: var(--tl-surface-sunken);
}

.tl-select[aria-invalid='true'] {
  border-color: var(--tl-danger);
}

.tl-select:focus-visible,
.tl-select[aria-expanded='true'] {
  border-color: var(--tl-focus);
  outline: var(--tl-focus-width) solid var(--tl-focus);
  outline-offset: -1px;
}

.tl-select:disabled {
  opacity: 0.55;
  cursor: not-allowed;
}

.tl-select__value {
  flex: 1;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.tl-select__value[data-placeholder] {
  color: var(--tl-text-muted);
}

.tl-select__chevron {
  display: inline-flex;
  flex: none;
  color: var(--tl-text-muted);
  font-size: 1.15em;
}

.tl-select__list {
  position: fixed;
  inset: auto;
  box-sizing: border-box;
  max-width: calc(100vw - 1rem);
  max-height: 17rem;
  margin: 0;
  padding: var(--tl-space-2);
  overflow-y: auto;
  border: var(--tl-border-width) solid var(--tl-border);
  border-radius: var(--tl-radius-md);
  background: var(--tl-surface-raised);
  color: var(--tl-text);
  font-family: var(--tl-font);
  font-size: var(--tl-text-md);
  box-shadow: var(--tl-shadow-md);
}

.tl-select__list[data-size='sm'] {
  font-size: var(--tl-text-sm);
}

.tl-select__list[data-size='lg'] {
  font-size: var(--tl-text-lg);
}

.tl-select__option {
  display: flex;
  align-items: center;
  gap: var(--tl-space-2);
  padding: 0.4375rem 0.5rem;
  border-radius: var(--tl-radius-sm);
  line-height: var(--tl-leading-snug);
  cursor: pointer;
}

.tl-select__option[data-active] {
  background: var(--tl-accent-soft);
}

.tl-select__option[aria-selected='true'] {
  font-weight: var(--tl-weight-medium);
}

.tl-select__option[aria-disabled='true'] {
  opacity: 0.5;
  cursor: not-allowed;
}

.tl-select__text {
  flex: 1;
}

.tl-select__description {
  display: block;
  color: var(--tl-text-muted);
  font-size: var(--tl-text-xs);
  font-weight: var(--tl-weight-regular);
}

.tl-select__check {
  flex: none;
  color: var(--tl-accent-text);
}
`;
// #endregion

/**
 * ```html
 * <tl-select label="言語" name="lang" value="ja">
 *   <option value="ja">日本語</option>
 *   <option value="en">English</option>
 * </tl-select>
 * ```
 *
 * - 選択肢は `<option>` か、`options`（`[{ value, label, description, disabled }]`）で渡す
 * - スロット：`icon-（選択肢の value）`。一覧の中に出る
 * - イベント：`tl-change`（`detail.value`）
 */
export class TlSelect extends TlFormElement {
  static override props = {
    value: '', label: '', description: '', error: '', placeholder: '選択してください', name: '',
    variant: 'outline', size: 'md', disabled: false, loading: false, required: false,
  };
  static override data = { options: [] };
  static override styles = `${styles}
:host { display: block; }
::slotted(svg) { flex: none; width: 1.15em; height: 1.15em; }`;

  declare value: string;
  declare label: string;
  declare description: string;
  declare error: string;
  declare placeholder: string;
  declare name: string;
  declare variant: 'outline' | 'filled';
  declare size: 'sm' | 'md' | 'lg';
  declare loading: boolean;
  declare required: boolean;
  declare options: ElementOption[];
  private initial = '';
  private open = false;
  private active = -1;
  private typed = { text: '', at: 0 };
  private readonly floating = new Floating({
    anchor: () => this.$('#input'),
    panel: () => this.root.querySelector<HTMLElement>('#list'),
    onDismiss: () => this.close(),
    matchWidth: true,
  });

  private get list(): ElementOption[] {
    return readOptions(this, this.options);
  }

  protected template() {
    return '<div class="tl-field" part="base"></div>';
  }

  protected override setup() {
    this.initial = this.value;
    this.watchChildren();
  }

  protected override reset() {
    this.value = this.initial;
  }

  disconnectedCallback() {
    this.open = false;
    this.floating.stop();
  }

  private close() {
    this.open = false;
    this.redraw();
  }

  private move(active: number) {
    this.active = active;
    this.open = true;
    this.redraw();
    this.root.querySelector(`#option-${active}`)?.scrollIntoView?.({ block: 'nearest' });
  }

  /** from から step 方向に、有効な項目を探す。なければ動かない。 */
  private seek(from: number, step: 1 | -1): number {
    const { list } = this;
    for (let i = from; i >= 0 && i < list.length; i += step) if (!list[i]!.disabled) return i;
    return this.active;
  }

  private show() {
    if (this.isDisabled || this.loading) return;
    const current = this.list.findIndex((option) => option.value === this.value && !option.disabled);
    this.move(current >= 0 ? current : this.seek(0, 1));
  }

  private commit(index: number) {
    const option = this.list[index];
    this.close();
    if (!option || option.disabled || option.value === this.value) return;
    this.value = option.value;
    this.emit('tl-change', { value: option.value });
  }

  private search(key: string) {
    const now = Date.now();
    const text = now - this.typed.at > 600 ? key : this.typed.text + key;
    this.typed = { text, at: now };
    // 同じ文字の連打は、その文字で始まる項目を順に巡る
    const repeated = [...text].every((char) => char === key);
    const query = (repeated ? key : text).toLowerCase();
    const { list } = this;
    const start = this.open ? this.active + (repeated ? 1 : 0) : 0;
    for (let i = 0; i < list.length; i++) {
      const index = (start + i) % list.length;
      const option = list[index]!;
      if (!option.disabled && option.label.toLowerCase().startsWith(query)) return this.move(index);
    }
  }

  private onKeyDown(event: KeyboardEvent) {
    if (this.isDisabled || this.loading || event.isComposing) return;
    const { key } = event;
    const last = this.list.length - 1;
    if (key.length === 1 && key !== ' ' && !event.ctrlKey && !event.metaKey && !event.altKey) this.search(key);
    else if (key === 'Home' || key === 'End') this.move(key === 'Home' ? this.seek(0, 1) : this.seek(last, -1));
    else if (!this.open) {
      if (!['ArrowDown', 'ArrowUp', 'Enter', ' '].includes(key)) return;
      this.show();
    } else if (key === 'Tab') return this.commit(this.active);
    else if (key === 'ArrowDown') this.move(this.seek(this.active + 1, 1));
    else if (key === 'ArrowUp') this.move(this.seek(this.active - 1, -1));
    else if (key === 'Enter' || key === ' ') this.commit(this.active);
    else return;
    event.preventDefault();
  }

  protected update() {
    const { value, open, active, list, required } = this;
    const selected = list.find((option) => option.value === value);
    patch(this.$('.tl-field'), field(this,
      h('button', {
        ...fieldAria(this, this),
        id: 'input', type: 'button', role: 'combobox', class: 'tl-select', part: 'control',
        'data-variant': this.variant, 'data-size': this.size,
        'aria-labelledby': this.label ? 'label' : undefined,
        'aria-haspopup': 'listbox', 'aria-expanded': open,
        'aria-controls': open ? 'list' : undefined,
        'aria-activedescendant': open && active >= 0 ? `option-${active}` : undefined,
        'aria-required': required || undefined, 'aria-busy': this.loading || undefined,
        disabled: this.isDisabled,
        onclick: () => (this.open ? this.close() : this.show()),
        onkeydown: (event: KeyboardEvent) => this.onKeyDown(event),
        onblur: () => this.open && this.close(),
      },
      h('span', { class: 'tl-select__value', 'data-placeholder': !selected }, selected?.label ?? this.placeholder),
      h('span', { class: 'tl-select__chevron' }, icon(this.loading ? 'spinner' : 'chevron-down'))),
      open && h('div', {
        id: 'list', role: 'listbox', popover: 'manual', class: 'tl-select__list', part: 'list', 'data-size': this.size,
        'aria-label': this.getAttribute('aria-label'), 'aria-labelledby': this.label ? 'label' : undefined,
        // 一覧を押してもボタンからフォーカスを外さない
        onmousedown: (event: Event) => event.preventDefault(),
      }, list.map((option, index) =>
        h('div', {
          key: option.value, id: `option-${index}`, role: 'option', class: 'tl-select__option',
          'aria-selected': option.value === value, 'aria-disabled': option.disabled || undefined, 'data-active': index === active,
          onpointermove: () => !option.disabled && index !== this.active && this.move(index),
          onclick: () => !option.disabled && this.commit(index),
        },
        this.has(`icon-${option.value}`) && h('slot', { name: `icon-${option.value}` }),
        h('span', { class: 'tl-select__text' }, option.label,
          option.description && h('span', { class: 'tl-select__description' }, option.description)),
        option.value === value && icon('check', { class: 'tl-select__check' })))),
    ));
    this.floating.sync();
    this.syncValue(value || null, required && !value, this.$('#input'));
  }
}

TlSelect.define('tl-select');

declare global {
  interface HTMLElementTagNameMap {
    'tl-select': TlSelect;
  }
}
