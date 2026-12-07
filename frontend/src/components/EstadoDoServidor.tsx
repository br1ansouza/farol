import type { Ref } from 'react';

import { useEstadoDoServidor } from '@/lib/servidor';

interface Props {
  aoTentar: () => void;
  ref?: Ref<HTMLElement>;
}

/** Diz o que está acontecendo quando o servidor demora, em vez de deixar a tela parada. */
export function EstadoDoServidor({ aoTentar, ref }: Props) {
  const estado = useEstadoDoServidor();
  if (estado === 'pronto') return null;

  return (
    <aside
      ref={ref}
      aria-live="polite"
      className="rounded-2xl border border-hairline bg-bg px-4 py-3 shadow-lg"
    >
      {estado === 'acordando' ? (
        <>
          <p className="flex items-center gap-2 font-medium text-body text-ink">
            <span aria-hidden="true" className="pulso size-2 rounded-full bg-ink" />
            Ligando o servidor
          </p>
          <p className="pt-1 text-caption text-ink-soft">
            Ele entra em repouso quando fica sem uso. A primeira conexão pode levar até um minuto; o
            app continua tentando sozinho.
          </p>
        </>
      ) : (
        <>
          <p className="font-medium text-body text-ink">Servidor indisponível</p>
          <p className="pt-1 text-caption text-ink-soft">
            O que aparece é o último estado conhecido. As posições deste aparelho ficam guardadas e
            sobem quando a conexão voltar.
          </p>
          <button
            type="button"
            onClick={aoTentar}
            className="mt-2 min-h-12 rounded-lg border border-hairline px-4 font-medium text-body text-ink active:opacity-70"
          >
            Tentar de novo
          </button>
        </>
      )}
    </aside>
  );
}
