import type { ButtonHTMLAttributes } from 'react';

type Variante = 'principal' | 'secundario';

interface Props extends ButtonHTMLAttributes<HTMLButtonElement> {
  variante?: Variante;
}

const estilos: Record<Variante, string> = {
  principal: 'bg-ink text-bg',
  secundario: 'border border-hairline text-ink',
};

export function Botao({
  variante = 'secundario',
  className = '',
  type = 'button',
  ...resto
}: Props) {
  return (
    <button
      type={type}
      className={`min-h-12 rounded-lg px-4 font-medium text-body transition-opacity duration-150 active:opacity-70 disabled:opacity-40 ${estilos[variante]} ${className}`}
      {...resto}
    />
  );
}
