import { ArrowRight } from 'lucide-react';
import { useState } from 'react';

import { Avatar } from '@/components/Avatar';
import { mensagemDe } from '@/lib/acesso';
import { aPe, destaque, distancia, duracao, quandoFoi, velocidade } from '@/lib/estado';
import { type Aparelho, buscarTracado, type Percurso } from '@/lib/grupo';
import { mapa } from '@/lib/mapa';

interface Props {
  percursos: Percurso[];
  aparelhos: Aparelho[];
}

/** Feed do grupo: o que cada aparelho percorreu. Tocar mostra o traçado no mapa. */
export function FolhaDePercursos({ percursos, aparelhos }: Props) {
  const [aberto, setAberto] = useState<string | null>(null);
  const [erro, setErro] = useState<string | null>(null);

  const mostrar = async (percurso: Percurso) => {
    setErro(null);
    if (aberto === percurso.id) {
      setAberto(null);
      mapa.definirTracado({ pontos: [] });
      return;
    }
    try {
      mapa.definirTracado({ pontos: await buscarTracado(percurso.id) });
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
      {erro && (
        <p role="alert" className="pb-2 text-body text-ink">
          {erro}
        </p>
      )}
      <ul className="flex flex-col gap-3 pt-2 pb-4">
        {percursos.map((percurso) => {
          const noMapa = aberto === percurso.id;
          const fotoHash = aparelhos.find((a) => a.id === percurso.aparelho_id)?.foto_hash ?? null;

          return (
            <li key={percurso.id}>
              <button
                type="button"
                aria-pressed={noMapa}
                onClick={() => mostrar(percurso)}
                className="flex w-full flex-col gap-4 rounded-2xl border border-hairline bg-surface p-4 text-left active:opacity-70 aria-pressed:border-ink"
              >
                <span className="flex items-center gap-3">
                  <Avatar
                    aparelhoId={percurso.aparelho_id}
                    nome={percurso.aparelho}
                    fotoHash={fotoHash}
                    tamanho={40}
                  />
                  <span className="min-w-0 flex-1">
                    <span className="block truncate font-medium text-body text-ink">
                      {percurso.aparelho}
                    </span>
                    <span className="block text-caption text-ink-faint tabular-nums">
                      {quandoFoi(percurso.inicio_em)}
                      {aPe(percurso) && ' · a pé'}
                    </span>
                  </span>
                  <span className="shrink-0 text-caption text-ink-soft">
                    {noMapa ? 'No mapa' : 'Ver no mapa'}
                  </span>
                </span>

                <Trajeto origem={percurso.origem} destino={percurso.destino} />

                <span className="grid grid-cols-4 gap-2 border-hairline border-t pt-3">
                  <Numero valor={duracao(percurso.duracao_s)} rotulo="Duração" />
                  <Numero valor={distancia(percurso.distancia_m)} rotulo="Distância" />
                  <Numero valor={velocidade(percurso.velocidade_media_ms)} rotulo="Média" />
                  <Numero {...destaque(percurso)} />
                </span>
              </button>
            </li>
          );
        })}
      </ul>
    </>
  );
}

/** De onde para onde, quando os dois lados são lugares do grupo; senão, o que houver. */
function Trajeto({ origem, destino }: { origem: string | null; destino: string | null }) {
  if (!origem && !destino) return null;

  return (
    <span className="flex items-center gap-2 text-body text-ink">
      <span className="min-w-0 truncate">{origem ?? 'Outro lugar'}</span>
      <ArrowRight size={18} aria-hidden="true" className="shrink-0 text-ink-faint" />
      <span className="sr-only">até</span>
      <span className="min-w-0 truncate">{destino ?? 'Outro lugar'}</span>
    </span>
  );
}

function Numero({ valor, rotulo }: { valor: string; rotulo: string }) {
  return (
    <span className="flex min-w-0 flex-col gap-0.5">
      <span className="truncate font-medium text-body text-ink tabular-nums">{valor}</span>
      <span className="text-caption text-ink-faint">{rotulo}</span>
    </span>
  );
}
