import { h, type Attributes, type Child } from './render';

interface FieldValues {
  label: string;
  description: string;
  error: string;
  required: boolean;
}

/** ラベル・説明・エラーの枠。`control` には id が `input` の要素を含める。 */
export const field = ({ label, description, error, required }: FieldValues, ...control: Child[]): Child[] => [
  label && h('label', { class: 'tl-field__label', id: 'label', for: 'input' }, label,
    required && h('span', { class: 'tl-field__required', 'aria-hidden': 'true' }, '*')),
  control,
  error && h('p', { class: 'tl-field__error', id: 'error' }, error),
  description && h('div', { class: 'tl-field__notes' }, h('p', { class: 'tl-field__description', id: 'description' }, description)),
];

/** 入力欄に付ける aria 属性。 */
export const fieldAria = (host: Element, { description, error }: Pick<FieldValues, 'description' | 'error'>): Attributes => ({
  'aria-label': host.getAttribute('aria-label'),
  'aria-description': host.getAttribute('aria-description'),
  'aria-invalid': error ? 'true' : undefined,
  'aria-describedby': [error && 'error', description && 'description'].filter(Boolean).join(' ') || undefined,
});
