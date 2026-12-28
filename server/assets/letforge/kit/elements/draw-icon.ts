/** アイコンなしの実装。各要素は Trellislet の既定のアイコンを使う。 */
import type { IconStyle } from '../core/presets';

export function drawIcon(_name: string, _style: IconStyle & { title?: string }): string | null {
  return null;
}
