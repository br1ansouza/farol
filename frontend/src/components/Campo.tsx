import type { InputHTMLAttributes } from 'react';

interface Props extends InputHTMLAttributes<HTMLInputElement> {
  rotulo: string;
  ajuda?: string;
}

export function Campo({ rotulo, ajuda, className = '', ...resto }: Props) {
  return (
    <label className="flex flex-col gap-1.5 text-caption text-ink-soft">
      {rotulo}
      <input
        className={`min-h-12 w-full rounded-lg border border-hairline bg-surface px-3 text-body text-ink placeholder:text-ink-faint ${className}`}
        autoComplete="off"
        autoCapitalize="off"
        spellCheck={false}
        {...resto}
      />
      {ajuda && <span className="text-ink-faint">{ajuda}</span>}
    </label>
  );
}
