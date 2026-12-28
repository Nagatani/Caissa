import { icons, setAttribute, TlFormElement } from './tl-base';

// #region styles: Switch
const styles = /* css */ `
.tl-switch {
  --_height: calc(1.375rem * var(--tl-text-scale));
  --_width: calc(2.375rem * var(--tl-text-scale));

  position: relative;
  display: inline-grid;
  grid-template-columns: auto 1fr;
  box-sizing: border-box;
  color: var(--tl-text);
  font-family: var(--tl-font);
  font-size: var(--tl-text-md);
  line-height: var(--tl-leading-normal);
}

.tl-switch[data-size='sm'] {
  --_height: calc(1.125rem * var(--tl-text-scale));
  --_width: calc(1.875rem * var(--tl-text-scale));

  font-size: var(--tl-text-sm);
}

.tl-switch[data-size='lg'] {
  --_height: calc(1.75rem * var(--tl-text-scale));
  --_width: calc(3.125rem * var(--tl-text-scale));

  font-size: var(--tl-text-lg);
}

.tl-switch[data-variant='card'] {
  display: grid;
  grid-template-columns: 1fr auto;
  column-gap: var(--tl-space-3);
  width: 100%;
  padding: var(--tl-space-3) var(--tl-space-4);
  border: var(--tl-border-width) solid var(--tl-border-strong);
  border-radius: var(--tl-radius-md);
  background: var(--tl-surface);
}

.tl-switch:has(.tl-switch__input:disabled) {
  opacity: 0.5;
}

.tl-switch__track {
  position: relative;
  display: inline-flex;
  align-items: center;
  width: var(--_width);
  height: 1.5em;
}

.tl-switch[data-variant='card'] .tl-switch__track {
  grid-row: 1 / span 2;
  grid-column: 2;
  align-self: center;
}

.tl-switch__input {
  box-sizing: border-box;
  width: 100%;
  height: var(--_height);
  margin: 0;
  border: var(--tl-border-width) solid var(--tl-border-strong);
  border-radius: var(--tl-radius-full);
  background: var(--tl-surface-sunken);
  appearance: none;
  cursor: pointer;
  transition: background-color var(--tl-duration);
}

.tl-switch__input:checked {
  border-color: var(--tl-border-filled);
  background: var(--tl-accent);
}

.tl-switch__input:focus-visible {
  outline: var(--tl-focus-width) solid var(--tl-focus);
  outline-offset: 2px;
}

.tl-switch__input:disabled {
  cursor: not-allowed;
}

.tl-switch__input[aria-busy='true'] {
  cursor: progress;
}

.tl-switch__thumb {
  --_thumb: calc(var(--_height) - var(--tl-border-width) * 2 - 0.25rem);

  position: absolute;
  left: calc(var(--tl-border-width) + 0.125rem);
  display: flex;
  align-items: center;
  justify-content: center;
  width: var(--_thumb);
  height: var(--_thumb);
  border-radius: var(--tl-radius-full);
  background: var(--tl-border-strong);
  color: var(--tl-surface);
  font-size: calc(var(--_thumb) * 0.9);
  pointer-events: none;
  transition:
    transform var(--tl-duration) var(--tl-ease),
    background-color var(--tl-duration);
}

.tl-switch__input:checked ~ .tl-switch__thumb {
  background: var(--tl-on-accent);
  color: var(--tl-accent);
  transform: translateX(calc(var(--_width) - var(--_height)));
}

.tl-switch__label {
  /* 間隔はラベル側の余白で取り、押しても反応しない隙間を作らない */
  padding-inline-start: 0.625rem;
  cursor: pointer;
}

.tl-switch[data-variant='card'] .tl-switch__label {
  grid-row: 1;
  grid-column: 1;
  padding-inline-start: 0;
  font-weight: var(--tl-weight-medium);
}

.tl-switch[data-variant='card'] .tl-switch__label::after {
  position: absolute;
  inset: 0;
  content: '';
}

.tl-switch:has(.tl-switch__input:disabled) .tl-switch__label {
  /* 間隔はラベル側の余白で取り、押しても反応しない隙間を作らない */
  padding-inline-start: 0.625rem;
  cursor: not-allowed;
}

.tl-switch__description {
  grid-column: 2;
  padding-inline-start: 0.625rem;
  color: var(--tl-text-muted);
  font-size: var(--tl-text-sm);
}

.tl-switch[data-variant='card'] .tl-switch__description {
  grid-column: 1;
  padding-inline-start: 0;
}
`;
// #endregion

/**
 * `<tl-switch name="notify" checked>通知を受け取る</tl-switch>`
 *
 * イベント：`tl-change`（`detail.checked`）
 */
export class TlSwitch extends TlFormElement {
  static override props = {
    checked: false,
    name: '',
    value: 'on',
    description: '',
    variant: 'plain',
    size: 'md',
    disabled: false,
    loading: false,
  };
  static override styles = `${styles}
:host { display: inline-block; }
:host([variant='card']) { display: block; }`;

  declare checked: boolean;
  declare name: string;
  declare value: string;
  declare description: string;
  declare variant: 'plain' | 'card';
  declare size: 'sm' | 'md' | 'lg';
  declare loading: boolean;
  private initial = false;

  protected template() {
    return `
      <div class="tl-switch" part="base">
        <span class="tl-switch__track">
          <input class="tl-switch__input" id="input" type="checkbox" role="switch" part="input">
          <span class="tl-switch__thumb">${icons.spinner}</span>
        </span>
        <label class="tl-switch__label" for="input"><slot></slot></label>
        <span class="tl-switch__description" id="description"></span>
      </div>`;
  }

  protected override setup() {
    this.initial = this.checked;
    const input = this.$<HTMLInputElement>('input');
    input.addEventListener('click', (event) => {
      if (this.loading) event.preventDefault();
    });
    input.addEventListener('change', () => {
      this.checked = input.checked;
      this.emit('tl-change', { checked: this.checked });
    });
  }

  protected override reset() {
    this.checked = this.initial;
  }

  protected update() {
    const base = this.$('.tl-switch');
    base.dataset.variant = this.variant;
    base.dataset.size = this.size;
    const input = this.$<HTMLInputElement>('input');
    input.checked = this.checked;
    input.disabled = this.isDisabled;
    this.forwardAria(input);
    setAttribute(input, 'aria-busy', this.loading && 'true');
    setAttribute(input, 'aria-disabled', this.loading && 'true');
    setAttribute(input, 'aria-describedby', this.description && 'description');
    this.root.querySelector('svg')!.toggleAttribute('hidden', !this.loading);
    this.$('#description').hidden = !this.description;
    this.$('#description').textContent = this.description;
    this.syncForm(this.checked ? this.value : null, input);
  }

  override click() {
    this.$('input').click();
  }
}

TlSwitch.define('tl-switch');

declare global {
  interface HTMLElementTagNameMap {
    'tl-switch': TlSwitch;
  }
}
