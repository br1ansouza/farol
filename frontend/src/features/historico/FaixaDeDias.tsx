import { type CSSProperties, useEffect, useRef } from 'react';

interface Props {
  /** Quantos dias de histórico o servidor guarda. */
  dias: number;
  /** O dia à mostra: 0 é hoje, 1 é ontem. */
  atras: number;
  aoEscolher: (atras: number) => void;
}

const semana = new Intl.DateTimeFormat('pt-BR', { weekday: 'short' });
const porExtenso = new Intl.DateTimeFormat('pt-BR', {
  weekday: 'long',
  day: 'numeric',
  month: 'long',
});

function diaDe(atras: number): Date {
  const dia = new Date();
  dia.setHours(12, 0, 0, 0);
  dia.setDate(dia.getDate() - atras);
  return dia;
}

/** "sáb." vira "sáb": na faixa não cabe pontuação. */
const abreviado = (dia: Date) => semana.format(dia).replace('.', '');

/**
 * Filtro de dia: uma faixa que corre para o lado, de hoje para trás. A marca do
 * dia escolhido desliza de um para o outro em vez de pular.
 */
export function FaixaDeDias({ dias, atras, aoEscolher }: Props) {
  const botoes = useRef<(HTMLButtonElement | null)[]>([]);

  // O dia escolhido nunca fica fora da vista, nem quando vem de fora da faixa.
  useEffect(() => {
    botoes.current[atras]?.scrollIntoView({
      inline: 'center',
      block: 'nearest',
      behavior: 'smooth',
    });
  }, [atras]);

  return (
    <div className="-mx-5 overflow-x-auto [mask-image:linear-gradient(to_right,transparent,black_20px,black_calc(100%-20px),transparent)] [scrollbar-width:none]">
      <div className="relative flex w-max gap-2 px-5">
        {/* A marca: um bloco só, que anda de um dia para o outro. Cada dia ocupa 3,5rem + 0,5rem de vão. */}
        <span
          aria-hidden="true"
          style={{ '--dia': atras } as CSSProperties}
          className="absolute top-0 left-5 h-full w-14 translate-x-[calc(var(--dia)*4rem)] rounded-2xl bg-ink transition-transform duration-300 ease-saida"
        />
        {Array.from({ length: dias }, (_, indice) => diaDe(indice)).map((dia, indice) => (
          <button
            key={dia.toDateString()}
            ref={(botao) => {
              botoes.current[indice] = botao;
            }}
            type="button"
            aria-pressed={indice === atras}
            aria-label={indice === 0 ? `Hoje, ${porExtenso.format(dia)}` : porExtenso.format(dia)}
            onClick={() => aoEscolher(indice)}
            className="relative flex h-16 w-14 shrink-0 flex-col items-center justify-center gap-0.5 rounded-2xl text-ink-soft transition-[color,transform] duration-200 ease-saida active:scale-95 aria-pressed:text-bg"
          >
            <span className="text-[0.6875rem] uppercase leading-4 tracking-wide">
              {indice === 0 ? 'Hoje' : abreviado(dia)}
            </span>
            <span className="font-semibold text-body tabular-nums">{dia.getDate()}</span>
          </button>
        ))}
      </div>
    </div>
  );
}
