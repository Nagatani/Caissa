/** 部品の中での役割と、Glyphlet のアイコン名の対応。 */
export const ICON_ROLES = {
  info: 'info',
  success: 'check-circle',
  warning: 'alert-triangle',
  danger: 'x-circle',
  search: 'search',
  sort: 'chevrons-up-down',
  asc: 'arrow-up',
  desc: 'arrow-down',
  email: 'mail',
  password: 'lock',
  tel: 'phone',
  url: 'link',
} as const;

export type IconRole = keyof typeof ICON_ROLES;

const INPUT_ROLES: readonly string[] = ['search', 'email', 'password', 'tel', 'url'] satisfies IconRole[];

/** 入力欄の `type` に合うアイコンの役割。なければ `undefined`。 */
export const inputRole = (type: string | null | undefined): IconRole | undefined =>
  type && INPUT_ROLES.includes(type) ? (type as IconRole) : undefined;
