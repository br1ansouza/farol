import { Bug, type LucideIcon, MapPin, Route, Smartphone, Users, X } from 'lucide-react';
import { type Ref, useEffect } from 'react';

import { Marca } from '@/components/Marca';

export type Destino = 'aparelhos' | 'percursos' | 'lugares' | 'grupo' | 'diagnostico';

interface Props {
  nomeDoGrupo: string;
  aoEscolher: (destino: Destino) => void;
  aoFechar: () => void;
  ref?: Ref<HTMLDivElement>;
}

const itens: { destino: Destino; rotulo: string; detalhe: string; icone: LucideIcon }[] = [
  { destino: 'aparelhos', rotulo: 'Aparelhos', detalhe: 'Quem está onde', icone: Smartphone },
  { destino: 'percursos', rotulo: 'Percursos', detalhe: 'O que cada um percorreu', icone: Route },
  { destino: 'lugares', rotulo: 'Lugares', detalhe: 'Casa, trabalho e outros', icone: MapPin },
  { destino: 'grupo', rotulo: 'Grupo', detalhe: 'Convites, perfil e atualização', icone: Users },
  {
    destino: 'diagnostico',
    rotulo: 'Diagnóstico',
    detalhe: 'Bateria, GPS e fila de envio',
    icone: Bug,
  },
];

/** Menu lateral: tudo o que não é o mapa fica a um toque daqui. */
export function Gaveta({ nomeDoGrupo, aoEscolher, aoFechar, ref }: Props) {
  // O botão voltar do Android fecha a gaveta em vez de sair do app.
  useEffect(() => {
    const aoTeclar = (evento: KeyboardEvent) => {
      if (evento.key === 'Escape') aoFechar();
    };
    window.addEventListener('keydown', aoTeclar);
    return () => window.removeEventListener('keydown', aoTeclar);
  }, [aoFechar]);

  return (
    <div ref={ref} className="fixed inset-0 z-40 flex">
      <nav
        aria-label="Menu"
        className="gaveta flex h-full w-[82%] max-w-80 flex-col border-hairline border-r bg-bg pt-[calc(env(safe-area-inset-top)+12px)] pb-[calc(env(safe-area-inset-bottom)+16px)]"
      >
        <div className="flex items-center justify-between px-5">
          <Marca />
          <button
            type="button"
            aria-label="Fechar menu"
            onClick={aoFechar}
            className="-mr-3 flex size-12 items-center justify-center text-ink-soft active:opacity-70"
          >
            <X size={22} aria-hidden="true" />
          </button>
        </div>

        <p className="truncate px-5 pt-5 pb-3 font-semibold text-ink text-title">{nomeDoGrupo}</p>

        <ul className="flex-1 overflow-y-auto border-hairline border-t">
          {itens.map(({ destino, rotulo, detalhe, icone: Icone }) => (
            <li key={destino}>
              <button
                type="button"
                onClick={() => aoEscolher(destino)}
                className="flex min-h-16 w-full items-center gap-4 px-5 text-left active:bg-surface"
              >
                <Icone size={22} aria-hidden="true" className="shrink-0 text-ink-soft" />
                <span className="min-w-0">
                  <span className="block text-body text-ink">{rotulo}</span>
                  <span className="block truncate text-caption text-ink-faint">{detalhe}</span>
                </span>
              </button>
            </li>
          ))}
        </ul>
      </nav>

      {/* Fora do menu: tocar fecha. */}
      <button
        type="button"
        aria-label="Fechar menu"
        onClick={aoFechar}
        className="h-full flex-1 bg-black/60"
      />
    </div>
  );
}
