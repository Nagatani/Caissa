export interface ElementOption {
  value: string;
  label: string;
  description?: string;
  /** 検索だけに使う言葉（tl-combobox）。 */
  keywords?: string;
  disabled?: boolean;
}

/** `options` が空なら、直下の `<option>` を読む。説明と検索語は `data-description` と `data-keywords` に書く。 */
export function readOptions(host: Element, options: ElementOption[]): ElementOption[] {
  if (options.length > 0) return options;
  return [...host.children].filter((child) => child.localName === 'option').map((child) => {
    const option = child as HTMLOptionElement;
    return {
      value: option.value,
      label: option.label || option.text,
      description: option.dataset.description,
      keywords: option.dataset.keywords,
      disabled: option.disabled,
    };
  });
}
