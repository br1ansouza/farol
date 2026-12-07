import { useState } from 'react';

import { mensagemDe } from '@/lib/acesso';
import { resumo, trajeto } from '@/lib/estado';
import { buscarTracado, type Percurso } from '@/lib/grupo';
import { mapa } from '@/lib/mapa';

const quando = new Intl.DateTimeFormat('pt-BR', {
  weekday: 'short',
  day: '2-digit',
  month: '2-digit',
  hour: '2-digit',
  minute: '2-digit',
});

/** Feed do grupo: o que cada aparelho percorreu. Tocar mostra o traçado no mapa. */
export function FolhaDePercursos({ percursos }: { percursos: Percurso[] }) {
  const [aberto, setAberto] = useState<string | null>(null);
  const [erro, setErro] = useState<string | null>(null);

  const mostrar = async (percurso: Percurso) => {
    setErro(null);
    if (aberto === percurso.id) {
      setAberto(null);
      await mapa.definirTracado({ pontos: [] });
      return;
    }
    try {
      const pontos = await buscarTracado(percurso.id);
      await mapa.definirTracado({ pontos });
      setAberto(percurso.id);
    } catch (falha) {
      setErro(mensagemDe(falha));
    }
  };

  if (percursos.length === 0) {
    return (
      <p className="py-3 text-body text-ink-soft">
        Nenhum percurso ainda. Eles aparecem sozinhos quando alguém do grupo anda de carro ou moto.
      </p>
    );
  }

  return (
    <>
      {erro && <p className="pb-2 text-body text-ink">{erro}</p>}
      <ul className="divide-y divide-hairline border-hairline border-t">
        {percursos.map((percurso) => (
          <li key={percurso.id}>
            <button
              type="button"
              aria-pressed={aberto === percurso.id}
              onClick={() => mostrar(percurso)}
              className="flex min-h-16 w-full flex-col justify-center gap-0.5 py-2.5 text-left active:opacity-70"
            >
              <span className="flex items-baseline justify-between gap-3">
                <span className="min-w-0 truncate text-body text-ink">
                  {percurso.aparelho}
                  <span className="text-ink-soft">
                    {' '}
                    · {trajeto(percurso.origem, percurso.destino)}
                  </span>
                </span>
                {aberto === percurso.id && (
                  <span className="shrink-0 text-caption text-ink">No mapa</span>
                )}
              </span>
              <span className="text-caption text-ink-soft tabular-nums">{resumo(percurso)}</span>
              <span className="text-caption text-ink-faint tabular-nums">
                {quando.format(new Date(percurso.inicio_em))}
              </span>
            </button>
          </li>
        ))}
      </ul>
    </>
  );
}
