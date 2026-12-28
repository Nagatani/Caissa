import type { Controller } from '../core/controller';
import { fitIcon, type IconVariant } from '../core/presets';
import { drawIcon } from './draw-icon';

const styles = (variant: IconVariant) => `
:host { display: inline-flex; flex: none; width: ${fitIcon(variant, '1.15em')}; height: ${fitIcon(variant, '1.15em')}; vertical-align: -0.2em; }
:host([hidden]) { display: none; }
svg { display: block; width: 100%; height: 100%; }`;

let current: Controller;

/**
 * `<lf-icon name="trash"></lf-icon>` を登録する。描き方は現在のテーマに従う。
 *
 * - 大きさは文字に合わせる。変えるときは CSS の `width` と `height`
 * - `label` 属性を付けると読み上げ対象になる。省略すると装飾扱い
 */
export function defineIcon(controller: Controller): void {
  current = controller;
  if (customElements.get('lf-icon')) return;

  class LfIcon extends HTMLElement {
    static observedAttributes = ['name', 'label'];
    readonly #root = this.attachShadow({ mode: 'open' });
    #unsubscribe?: () => void;

    connectedCallback() {
      this.#unsubscribe = current.subscribe(() => this.#draw());
      this.#draw();
    }

    disconnectedCallback() {
      this.#unsubscribe?.();
      this.#unsubscribe = undefined;
    }

    attributeChangedCallback() {
      if (this.#unsubscribe) this.#draw();
    }

    #draw() {
      const { icon } = current.getSnapshot().theme;
      const svg = drawIcon(this.getAttribute('name') ?? '', { ...icon, title: this.getAttribute('label') ?? undefined });
      this.#root.innerHTML = `<style>${styles(icon.variant)}</style>${svg ?? ''}`;
    }
  }
  customElements.define('lf-icon', LfIcon);
}
