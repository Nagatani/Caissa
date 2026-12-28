import { createController, type Controller, type ControllerOptions } from '../core/controller';
import { connectIcons } from './connect-icons';
import { connectSounds } from './connect-sounds';
import { defineIcon } from './lf-icon';
import { applyUiIcons } from './ui-icons';

export * from '../core/index';
export { connectIcons, connectSounds, defineIcon };

export interface StartOptions extends ControllerOptions {
  /** 音とアイコンを付ける範囲。省略時はページ全体。 */
  root?: Document | HTMLElement;
}

export interface Letforge extends Controller {
  /** 音とアイコンの連動を止める。 */
  stop(): void;
}

/**
 * `tl-*` 要素に、テーマ・音・アイコンの連動を付ける。ページで一度だけ呼ぶ。
 *
 * ```ts
 * const letforge = startLetforge({ initial: { preset: 'soft' } });
 * letforge.setPreset('brutal');
 * ```
 */
export function startLetforge({ root = document, ...options }: StartOptions = {}): Letforge {
  const controller = createController(options);
  defineIcon(controller);
  let variant = controller.getSnapshot().theme.icon.variant;
  applyUiIcons(variant);
  const stops = [
    controller.subscribe(() => {
      const next = controller.getSnapshot().theme.icon.variant;
      if (next === variant) return;
      variant = next;
      applyUiIcons(next);
    }),
    controller.connect(root instanceof HTMLElement ? root : undefined),
    connectSounds(root, controller),
    connectIcons(root),
  ];
  return {
    ...controller,
    stop() {
      for (const stop of stops) stop();
    },
  };
}
