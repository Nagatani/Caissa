import { PRESETS } from '../core/presets';
import { ICON_ROLES, inputRole, type IconRole } from '../core/icons';
import { drawIcon } from './draw-icon';

const AUTO = 'data-lf-auto';
const TARGETS = 'tl-alert, tl-input';

const isAlertVariant = (value: string): value is 'info' | 'success' | 'warning' | 'danger' =>
  ['info', 'success', 'warning', 'danger'].includes(value);

function roleOf(host: Element): { slot: string; role: IconRole | undefined } {
  if (host.localName === 'tl-input') return { slot: 'leading', role: inputRole(host.getAttribute('type')) };
  const variant = host.getAttribute('variant') ?? 'info';
  return { slot: 'icon', role: isAlertVariant(variant) ? variant : 'info' };
}

/** 利用者がスロットに何も入れていなければ、役割に合う `<lf-icon>` を入れる。 */
function decorate(host: Element) {
  const { slot, role } = roleOf(host);
  const auto = host.querySelector(`:scope > [${AUTO}]`);
  const name = role && ICON_ROLES[role];
  const taken = host.querySelector(`:scope > [slot="${slot}"]:not([${AUTO}])`);
  if (!name || taken || drawIcon(name, PRESETS.minimal.icon) === null) {
    auto?.remove();
    return;
  }
  if (auto?.getAttribute('name') === name) return;
  const icon = auto ?? document.createElement('lf-icon');
  icon.setAttribute(AUTO, '');
  icon.setAttribute('slot', slot);
  icon.setAttribute('name', name);
  if (!auto) host.append(icon);
}

/** `<tl-alert>` と `<tl-input>` に、種類に合うアイコンを自動で入れる。あとから増えた要素にも効く。 */
export function connectIcons(root: Document | HTMLElement): () => void {
  for (const host of root.querySelectorAll(TARGETS)) decorate(host);
  const observer = new MutationObserver((records) => {
    const hosts = new Set<Element>();
    for (const { target, addedNodes } of records) {
      if (target instanceof Element && target.matches(TARGETS)) hosts.add(target);
      for (const node of addedNodes) {
        if (!(node instanceof Element)) continue;
        if (node.matches(TARGETS)) hosts.add(node);
        for (const host of node.querySelectorAll(TARGETS)) hosts.add(host);
      }
    }
    for (const host of hosts) decorate(host);
  });
  observer.observe(root, { childList: true, subtree: true, attributeFilter: ['variant', 'type'] });
  return () => observer.disconnect();
}
