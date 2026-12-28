import { drawn, icons, type ElementIconName } from '../tl-base';

/**
 * Shadow DOM の中身を宣言的に書くための最小限の道具。
 * `patch()` は前回との差だけを書き換えるので、フォーカスや入力途中の文字が失われない。
 * 文字は必ず textContent か属性として入り、HTML としては解釈されない。
 */

type Handler = (event: any) => void; // イベントの型は、使う側の引数で決める
type Attribute = string | number | boolean | null | undefined | Handler;
export type Attributes = Record<string, Attribute | object>;

interface VNode {
  tag: string;
  key?: string | number;
  attrs: Attributes;
  children: Child[];
}
export type Child = VNode | Node | string | number | boolean | null | undefined | Child[];
/** 利用者が渡す表示内容。要素を渡すと、そのまま中に置く。 */
export type Content = string | number | Node;

/**
 * 要素を書く。`on*` に関数を渡すとイベント、`.name` に渡すとプロパティになる。
 * 並べ替わる一覧の要素には `key` を付ける。
 */
export function h(tag: string, attrs?: Attributes | null, ...children: Child[]): VNode {
  const { key, ...rest } = attrs ?? {};
  return { tag, key: key as string | number | undefined, attrs: rest, children };
}

type IconName = ElementIconName | 'spinner';
export const icon = (name: IconName, attrs: Attributes = {}): VNode => ({ tag: `svg:${name}`, attrs, children: [] });

/** 部品の中のボタン。使う側のスタイル区間に Button を加える。 */
export const button = (attrs: Attributes, ...children: Child[]): VNode =>
  h('button', { type: 'button', class: 'tl-button', 'data-variant': 'outline', 'data-size': 'md', ...attrs },
    h('span', { class: 'tl-button__content' }, ...children));

export const iconButton = (label: string, name: IconName, attrs: Attributes = {}): VNode =>
  button({ 'data-variant': 'ghost', 'data-size': 'sm', 'data-icon-only': true, 'aria-label': label, ...attrs }, icon(name));

function createIcon(tag: string): Element {
  const name = tag.slice(4);
  const camel = (name === 'chevron-down' ? 'chevron' : name.replace(/-(\w)/g, (_, char: string) => char.toUpperCase())) as keyof typeof icons;
  const source = icons[camel];
  const template = document.createElement('template');
  template.innerHTML = typeof source === 'function' ? source() : source;
  return template.content.firstElementChild!;
}

const listeners = new WeakMap<Element, Record<string, Handler | undefined>>();

function listen(el: Element, type: string, handler: Handler | undefined) {
  const own = listeners.get(el) ?? {};
  listeners.set(el, own);
  if (!(type in own)) el.addEventListener(type, (event) => own[type]?.(event));
  own[type] = handler;
}

function apply(el: Element, attrs: Attributes, before: Record<string, unknown>) {
  for (const name of new Set([...Object.keys(before), ...Object.keys(attrs)])) {
    const value = attrs[name];
    if (name.startsWith('.')) {
      if (value !== before[name]) (el as unknown as Record<string, unknown>)[name.slice(1)] = value;
    } else if (name.startsWith('on')) {
      listen(el, name.slice(2), value as Handler | undefined);
    } else if (el instanceof HTMLInputElement && (name === 'value' || name === 'checked')) {
      // 利用者の操作で変わるので、前回の値ではなく今の状態と比べる
      if (name === 'checked') el.checked = Boolean(value);
      else if (el.value !== String(value ?? '')) el.value = String(value ?? '');
      if (name === 'value' && el.type === 'radio') el.setAttribute('value', String(value));
    } else if (value !== before[name]) {
      const off = value === null || value === undefined || (value === false && !name.startsWith('aria-'));
      if (off) el.removeAttribute(name);
      else el.setAttribute(name, value === true && !name.startsWith('aria-') ? '' : String(value));
    }
  }
}

/** 入れ子の配列を平らにし、書いた位置か `key` を名札にする。条件で消えた分の位置も数える。 */
function flatten(children: Child[], prefix = ''): Array<[key: string, child: VNode | Node | string]> {
  return children.flatMap((child, index): Array<[string, VNode | Node | string]> => {
    if (Array.isArray(child)) return flatten(child, `${prefix}${index}.`);
    if (child === null || child === undefined || typeof child === 'boolean' || child === '') return [];
    if (typeof child === 'string' || typeof child === 'number') return [[`${prefix}${index}`, String(child)]];
    if (child instanceof Node) return [[`${prefix}${index}`, child]];
    return [[`${prefix}${child.key === undefined ? index : `:${child.key}`}`, child]];
  });
}

function kindOf(node: Node): string {
  if (node.nodeType === 3) return '#text';
  const el = node as Element;
  return el.localName === 'svg' ? `svg:${el.getAttribute('data-icon')}` : el.localName;
}

function draw(child: VNode | Node | string, key: string, old: Node | undefined): Node {
  if (child instanceof Node) return child;
  const kind = typeof child === 'string' ? '#text' : child.tag;
  const reuse = old && kindOf(old) === kind ? old : undefined;
  if (typeof child === 'string') {
    const text = (reuse as Text | undefined) ?? document.createTextNode(child);
    if (text.data !== child) text.data = child;
    drawn.set(text, { key, attrs: {} });
    return text;
  }
  const isIcon = kind.startsWith('svg:');
  const el = (reuse as Element | undefined) ?? (isIcon ? createIcon(kind) : document.createElement(kind));
  apply(el, child.attrs, reuse ? (drawn.get(reuse)?.attrs ?? {}) : {});
  drawn.set(el, { key, attrs: child.attrs });
  if (!isIcon) patch(el, child.children);
  return el;
}

/** `parent` の中身を `children` に合わせる。 */
export function patch(parent: Node, children: Child[]): void {
  const before = new Map<string, Node>();
  for (const node of parent.childNodes) {
    const memo = drawn.get(node);
    if (memo) before.set(memo.key, node);
  }
  const next = flatten(children).map(([key, child]) => draw(child, key, before.get(key)));
  const keep = new Set(next);
  for (const node of [...parent.childNodes]) if (!keep.has(node)) node.remove();
  // フォーカスのある要素は動かすとフォーカスを失うので、手前にある要素の方を後ろへ回す
  const active = (parent.getRootNode() as Document | ShadowRoot).activeElement ?? null;
  let at = parent.firstChild;
  for (const node of next) {
    if (active && node !== at && node.parentNode === parent && node.contains(active)) {
      while (at !== node) {
        const following: ChildNode | null = at!.nextSibling;
        parent.appendChild(at!);
        at = following;
      }
    }
    if (node === at) at = at.nextSibling;
    else parent.insertBefore(node, at);
  }
}
