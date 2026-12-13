import { type CSSProperties, useCallback, useEffect, useRef, useState } from 'react';
import { flushSync } from 'react-dom';

import { Botao } from '@/components/Botao';
import { Marca } from '@/components/Marca';
import { acesso } from '@/lib/acesso';
import { semMovimento } from '@/lib/animacao';

type Estado = 'pedindo' | 'recusado' | 'liberado';

// Os sulcos de uma digital (desenho do Lucide, ISC), um traço por vez.
const SULCOS = [
  'M2 12a10 10 0 0 1 18-6',
  'M5 19.5C5.5 18 6 15 6 12a6 6 0 0 1 .34-2',
  'M9 6.8a6 6 0 0 1 9 5.2v2',
  'M12 10a2 2 0 0 0-2 2c0 1.02-.1 2.51-.26 4',
  'M14 13.12c0 2.38 0 6.38-1 8.88',
  'M21.8 16c.2-2 .131-5.354 0-6',
  'M17.29 21.02c.12-.6.43-2.3.5-3.02',
  'M8.65 22c.21-.66.45-1.32.57-2',
  'M2 16h.01',
];

const textos: Record<Estado, { titulo: string; detalhe: string }> = {
  pedindo: {
    titulo: 'Bloqueado',
    detalhe: 'Confirme com a digital, o rosto ou o bloqueio de tela para abrir.',
  },
  recusado: {
    titulo: 'Não confirmado',
    detalhe: 'Toque em Desbloquear para tentar de novo.',
  },
  liberado: { titulo: 'Liberado', detalhe: 'Abrindo o mapa.' },
};

/**
 * Troca a tela de bloqueio pelo app abrindo um círculo a partir do farol. Onde
 * o navegador não faz essa transição, ou com animação reduzida, só troca.
 */
function abrir(farol: Element | null, aoLiberar: () => void) {
  if (semMovimento() || !document.startViewTransition || !farol) return aoLiberar();

  const { left, top, width, height } = farol.getBoundingClientRect();
  const raiz = document.documentElement;
  raiz.style.setProperty('--abrir-x', `${left + width / 2}px`);
  raiz.style.setProperty('--abrir-y', `${top + height / 2}px`);
  raiz.classList.add('abrindo');

  const transicao = document.startViewTransition(() => flushSync(aoLiberar));
  void transicao.finished.finally(() => raiz.classList.remove('abrindo'));
}

/** Pede biometria ou o bloqueio de tela antes de mostrar onde as pessoas estão. */
export function Bloqueio({ aoLiberar }: { aoLiberar: () => void }) {
  const [estado, setEstado] = useState<Estado>('pedindo');
  const farol = useRef<HTMLDivElement>(null);
  const feixes = useRef<SVGGElement>(null);

  const pedir = useCallback(async () => {
    setEstado('pedindo');
    const { liberado } = await acesso.desbloquear();
    setEstado(liberado ? 'liberado' : 'recusado');
  }, []);

  useEffect(() => {
    void pedir();
  }, [pedir]);

  // Liberado: os dois feixes fecham o círculo e, quando fecham, o app se abre.
  useEffect(() => {
    if (estado !== 'liberado') return;
    const arcos = semMovimento() ? [] : Array.from(feixes.current?.children ?? []);
    const fechando = arcos.map(
      (arco) =>
        arco.animate([{ strokeDasharray: '100 0' }], {
          duration: 340,
          easing: 'cubic-bezier(0.16, 1, 0.3, 1)',
          fill: 'forwards',
        }).finished,
    );

    let ativo = true;
    void Promise.all(fechando).then(() => {
      if (ativo) abrir(farol.current, aoLiberar);
    });
    return () => {
      ativo = false;
    };
  }, [estado, aoLiberar]);

  const { titulo, detalhe } = textos[estado];

  return (
    <main className="flex min-h-dvh flex-col overflow-hidden px-5 pt-[calc(env(safe-area-inset-top)+20px)] pb-[calc(env(safe-area-inset-bottom)+24px)]">
      <h1 className="animate-subir">
        <Marca />
      </h1>

      {/* Acima do meio da tela: a confirmação do Android sobe por baixo e cobre a metade de baixo. */}
      <section className="flex flex-1 flex-col items-center justify-center gap-9 pb-[18dvh] text-center">
        <div
          ref={farol}
          data-estado={estado}
          className="group relative flex size-44 animate-brotar items-center justify-center transition-[scale,opacity] duration-300 ease-saida data-[estado=liberado]:scale-110 data-[estado=recusado]:animate-negar"
        >
          {/* O clarão que se espalha, enquanto espera. */}
          <span
            aria-hidden="true"
            className="absolute inset-4 animate-onda rounded-full border border-ink-faint group-data-[estado=recusado]:hidden"
          />
          <span
            aria-hidden="true"
            className="absolute inset-4 animate-onda rounded-full border border-ink-faint [animation-delay:1.2s] group-data-[estado=recusado]:hidden"
          />

          {/* O farol visto de cima: os dois feixes da marca dando a volta. */}
          <svg viewBox="0 0 100 100" aria-hidden="true" className="absolute inset-0 size-full">
            <circle
              cx="50"
              cy="50"
              r="39"
              fill="none"
              strokeWidth="1"
              className="stroke-hairline"
            />
            <g
              ref={feixes}
              fill="none"
              strokeLinecap="round"
              className="origin-center animate-girar group-data-[estado=recusado]:[animation-play-state:paused]"
            >
              <circle
                cx="50"
                cy="50"
                r="39"
                pathLength="100"
                strokeWidth="3"
                strokeDasharray="20 80"
                className="stroke-ink transition-opacity duration-200 group-data-[estado=recusado]:opacity-40"
              />
              <circle
                cx="50"
                cy="50"
                r="46"
                pathLength="100"
                strokeWidth="3"
                strokeDasharray="20 80"
                className="stroke-ink-faint transition-opacity duration-200 group-data-[estado=recusado]:opacity-40"
              />
            </g>
          </svg>

          {/* A digital se desenha, sulco por sulco. */}
          <svg
            viewBox="0 0 24 24"
            aria-hidden="true"
            fill="none"
            strokeWidth="1.5"
            strokeLinecap="round"
            strokeLinejoin="round"
            className="size-20 stroke-ink transition-[opacity,scale] duration-300 ease-saida group-data-[estado=liberado]:scale-75 group-data-[estado=liberado]:opacity-0 group-data-[estado=recusado]:opacity-50"
          >
            {SULCOS.map((sulco, ordem) => (
              <path
                key={sulco}
                d={sulco}
                pathLength="1"
                strokeDasharray="1"
                style={{ '--ordem': ordem } as CSSProperties}
                className="animate-tracar [animation-delay:calc(var(--ordem)*70ms+180ms)]"
              />
            ))}
          </svg>
        </div>

        {/* A chave refaz o texto a cada estado: ele entra de novo. */}
        <div key={estado} aria-live="polite" className="flex animate-subir flex-col gap-2">
          <h2 className="font-semibold text-ink text-title">{titulo}</h2>
          <p className="max-w-[30ch] text-body text-ink-soft">{detalhe}</p>
        </div>
      </section>

      {estado === 'recusado' && (
        <Botao variante="principal" onClick={pedir} className="animate-subir">
          Desbloquear
        </Botao>
      )}
    </main>
  );
}
