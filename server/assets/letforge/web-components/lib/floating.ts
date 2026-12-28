import { computePosition, type Side } from './position';

interface Options {
  anchor: () => HTMLElement;
  /** 開いている間だけ存在する面。閉じているときは `null`。 */
  panel: () => HTMLElement | null;
  /** 外側を押したときと Esc で呼ばれる。 */
  onDismiss: (reason: 'outside' | 'escape') => void;
  side?: () => Side;
  gap?: number;
  matchWidth?: boolean;
}

/** 面を Popover API で最前面に出し、基準の要素に追従させる。描き直すたびに `sync()` を呼ぶ。 */
export class Floating {
  private readonly options: Options;
  private current: HTMLElement | null = null;

  constructor(options: Options) {
    this.options = options;
  }

  sync(): void {
    const panel = this.options.panel();
    if (panel !== this.current) {
      this.stop();
      if (!panel) return;
      this.current = panel;
      panel.showPopover?.();
      window.addEventListener('scroll', this.place, true);
      window.addEventListener('resize', this.place);
      document.addEventListener('pointerdown', this.onPointerDown);
      document.addEventListener('keydown', this.onKeyDown, true);
    }
    if (panel) this.place();
  }

  stop(): void {
    this.current = null;
    window.removeEventListener('scroll', this.place, true);
    window.removeEventListener('resize', this.place);
    document.removeEventListener('pointerdown', this.onPointerDown);
    document.removeEventListener('keydown', this.onKeyDown, true);
  }

  private inside(event: Event): boolean {
    const path = event.composedPath();
    return path.includes(this.options.anchor()) || (this.current !== null && path.includes(this.current));
  }

  private place = () => {
    const panel = this.current;
    if (!panel) return;
    const { anchor, side, gap = 6, matchWidth } = this.options;
    const rect = anchor().getBoundingClientRect();
    if (matchWidth) panel.style.minWidth = `${rect.width}px`;
    const next = computePosition(
      rect,
      { width: panel.offsetWidth, height: panel.offsetHeight },
      { width: document.documentElement.clientWidth, height: window.innerHeight },
      { side: side?.() ?? 'bottom', align: 'start', gap },
    );
    panel.style.left = `${next.left}px`;
    panel.style.top = `${next.top}px`;
    panel.dataset.side = next.side;
  };

  private onPointerDown = (event: Event) => {
    if (!this.inside(event)) this.options.onDismiss('outside');
  };

  private onKeyDown = (event: KeyboardEvent) => {
    if (event.key !== 'Escape' || event.isComposing || !this.inside(event)) return;
    event.preventDefault(); // 外側の dialog まで閉じないようにする
    event.stopPropagation();
    this.options.onDismiss('escape');
  };
}
