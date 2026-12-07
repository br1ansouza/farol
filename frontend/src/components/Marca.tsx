/** Símbolo do Farol: o ponto é o aparelho, as duas faixas são o feixe de luz. */
export function Marca({ tamanho = 32 }: { tamanho?: number }) {
  return (
    <span className="flex items-center gap-2.5">
      <svg width={tamanho} height={tamanho} viewBox="0 0 512 512" aria-hidden="true">
        <g transform="translate(256 256) scale(0.92) translate(-288 -224)">
          <g className="fill-ink stroke-ink" strokeWidth="10" strokeLinejoin="round">
            <circle cx="170" cy="342" r="46" stroke="none" />
            <path d="M200.1 259.3L234.3 165.3A188 188 0 0 1 346.7 277.7L252.7 311.9A88 88 0 0 0 200.1 259.3Z" />
          </g>
          <path
            className="fill-ink-faint stroke-ink-faint"
            strokeWidth="10"
            strokeLinejoin="round"
            d="M243.2 140.9L272.6 60.1A300 300 0 0 1 451.9 239.4L371.1 268.8A214 214 0 0 0 243.2 140.9Z"
          />
        </g>
      </svg>
      <span className="font-medium text-body text-ink uppercase tracking-[0.28em]">Farol</span>
    </span>
  );
}
