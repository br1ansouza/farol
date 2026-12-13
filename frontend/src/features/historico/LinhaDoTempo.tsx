import { Car, Footprints } from 'lucide-react';
import type { CSSProperties, ReactNode } from 'react';

import { aPe, distancia, duracao, haQuantoTempo, horaDe, velocidade } from '@/lib/estado';
import type { PercursoDoDia } from '@/lib/grupo';
import { type Item, type Parada, tempoNaParada } from '@/lib/historico';

interface Props {
  itens: Item[];
  /** O percurso que está em destaque no mapa. */
  escolhido: string | null;
  /** O relógio da tela no dia de hoje; nulo em dia que já acabou. */
  agora: number | null;
  aoEscolher: (percurso: PercursoDoDia) => void;
  aoTocarParada: (parada: Parada) => void;
}

// Cada linha entra um instante depois da anterior; a partir daqui, todas juntas.
const ESCALONADAS = 10;

const entrada = (indice: number) => ({ '--ordem': Math.min(indice, ESCALONADAS) }) as CSSProperties;

/**
 * O dia de cima para baixo: onde o aparelho parou e, entre uma parada e outra,
 * a viagem. Tocar na viagem a destaca no mapa e abre os números dela.
 */
export function LinhaDoTempo({ itens, escolhido, agora, aoEscolher, aoTocarParada }: Props) {
  const ultimo = itens[itens.length - 1];
  const aCaminho = ultimo?.tipo === 'viagem' && ultimo.percurso.em_andamento;

  return (
    <div className="relative pb-6">
      {/* O fio que liga as paradas: cresce de cima para baixo, uma vez. */}
      <span
        aria-hidden="true"
        className="absolute top-6 bottom-12 left-[calc(0.625rem-1px)] w-0.5 origin-top animate-crescer rounded-full bg-hairline"
      />

      <ol className="relative flex flex-col gap-2">
        {itens.map((item, indice) => (
          <li
            key={item.chave}
            style={entrada(indice)}
            className="relative grid animate-subir grid-cols-[1.25rem_minmax(0,1fr)] gap-x-3 [animation-delay:calc(var(--ordem)*45ms)]"
          >
            {item.tipo === 'parada' && (
              <LinhaDaParada
                parada={item}
                ultima={indice === itens.length - 1}
                agora={agora}
                aoTocar={() => aoTocarParada(item)}
              />
            )}
            {item.tipo === 'viagem' && (
              <CartaoDaViagem
                percurso={item.percurso}
                escolhido={item.percurso.id === escolhido}
                aoTocar={() => aoEscolher(item.percurso)}
              />
            )}
            {item.tipo === 'lacuna' && (
              <>
                <No>
                  <span className="size-2.5 rounded-full border-2 border-ink-faint border-dashed bg-bg" />
                </No>
                <p className="flex min-h-10 items-center text-caption text-ink-faint tabular-nums">
                  Sem registro das {horaDe(item.de)} às {horaDe(item.ate)}
                </p>
              </>
            )}
          </li>
        ))}

        {aCaminho && (
          <li
            style={entrada(itens.length)}
            className="relative grid animate-subir grid-cols-[1.25rem_minmax(0,1fr)] gap-x-3 [animation-delay:calc(var(--ordem)*45ms)]"
          >
            <No>
              <span className="relative flex size-2.5">
                <span className="absolute inset-0 animate-onda rounded-full bg-ink" />
                <span className="relative size-2.5 rounded-full bg-ink" />
              </span>
            </No>
            <p className="flex min-h-12 items-center text-body text-ink">A caminho agora</p>
          </li>
        )}
      </ol>
    </div>
  );
}

/** O ponto no fio. O fundo da cor da folha corta o fio por trás dele. */
function No({ children }: { children: ReactNode }) {
  return (
    <span aria-hidden="true" className="relative flex min-h-12 items-center justify-center">
      <span className="flex animate-brotar rounded-full bg-bg p-1 [animation-delay:calc(var(--ordem)*45ms+120ms)]">
        {children}
      </span>
    </span>
  );
}

function LinhaDaParada({
  parada,
  ultima,
  agora,
  aoTocar,
}: {
  parada: Parada;
  ultima: boolean;
  agora: number | null;
  aoTocar: () => void;
}) {
  const lugar = parada.lugar ?? 'Outro lugar';
  const tempo = tempoNaParada(parada);

  return (
    <>
      <No>
        <span
          data-ultima={ultima || undefined}
          className="size-2.5 rounded-full border-2 border-ink-soft bg-bg data-ultima:border-ink data-ultima:bg-ink"
        />
      </No>
      <button
        type="button"
        aria-label={`Mostrar ${lugar} no mapa`}
        disabled={!parada.ponto}
        onClick={aoTocar}
        className="flex min-h-12 min-w-0 flex-col justify-center rounded-lg text-left transition-opacity duration-150 active:opacity-60"
      >
        <span className="w-full truncate font-medium text-body text-ink">{lugar}</span>
        <span className="text-caption text-ink-faint tabular-nums">
          {quando(parada, tempo, agora)}
        </span>
      </button>
    </>
  );
}

/** "Saiu às 09:11", "09:16 – 09:58 · 42 min" ou "Chegou às 20:55 · há 12 min". */
function quando(parada: Parada, tempo: number | null, agora: number | null): string {
  if (!parada.chegou_em) return parada.saiu_em ? `Saiu às ${horaDe(parada.saiu_em)}` : '';
  if (parada.saiu_em && tempo !== null) {
    return `${horaDe(parada.chegou_em)} – ${horaDe(parada.saiu_em)} · ${duracao(tempo)}`;
  }
  const chegou = `Chegou às ${horaDe(parada.chegou_em)}`;
  return agora === null ? chegou : `${chegou} · ${haQuantoTempo(parada.chegou_em, agora)}`;
}

function CartaoDaViagem({
  percurso,
  escolhido,
  aoTocar,
}: {
  percurso: PercursoDoDia;
  escolhido: boolean;
  aoTocar: () => void;
}) {
  const Icone = aPe(percurso) ? Footprints : Car;
  const numeros = [
    { rotulo: 'Duração', valor: duracao(percurso.duracao_s) },
    percurso.velocidade_maxima_ms === null
      ? { rotulo: 'Média', valor: velocidade(percurso.velocidade_media_ms) }
      : { rotulo: 'Máxima', valor: velocidade(percurso.velocidade_maxima_ms) },
    { rotulo: 'Parado', valor: percurso.parado_s < 60 ? '0 min' : duracao(percurso.parado_s) },
  ];

  return (
    <button
      type="button"
      aria-pressed={escolhido}
      onClick={aoTocar}
      className="group col-start-2 flex flex-col rounded-2xl border border-hairline bg-surface p-4 text-left transition-[border-color,background-color,transform] duration-200 ease-saida active:scale-[0.98] aria-pressed:border-ink aria-pressed:bg-raised"
    >
      <span className="flex items-center gap-3">
        <span className="flex size-10 shrink-0 items-center justify-center rounded-full bg-raised text-ink transition-colors duration-200 group-aria-pressed:bg-ink group-aria-pressed:text-bg">
          <Icone size={20} aria-hidden="true" />
        </span>
        <span className="min-w-0 flex-1">
          <span className="block font-medium text-body text-ink tabular-nums">
            {horaDe(percurso.inicio_em)}
            <span aria-hidden="true" className="px-1.5 text-ink-faint">
              →
            </span>
            <span className="sr-only"> até </span>
            {percurso.fim_em ? horaDe(percurso.fim_em) : 'agora'}
          </span>
          <span className="block text-caption text-ink-soft tabular-nums">
            {duracao(percurso.duracao_s)} · {aPe(percurso) ? 'a pé' : 'média'}{' '}
            {velocidade(percurso.velocidade_media_ms)}
          </span>
        </span>
        <span className="shrink-0 font-semibold text-body text-ink tabular-nums">
          {distancia(percurso.distancia_m)}
        </span>
      </span>

      {/* Os números só da viagem escolhida. A grade abre de 0fr a 1fr: a altura anima sem medir nada. */}
      <span className="grid grid-rows-[0fr] opacity-0 transition-[grid-template-rows,opacity] duration-300 ease-saida group-aria-pressed:grid-rows-[1fr] group-aria-pressed:opacity-100">
        <span className="overflow-hidden">
          <span className="mt-4 grid grid-cols-3 gap-2 border-hairline border-t pt-3">
            {numeros.map(({ rotulo, valor }) => (
              <span key={rotulo} className="flex min-w-0 flex-col gap-0.5">
                <span className="truncate font-medium text-body text-ink tabular-nums">
                  {valor}
                </span>
                <span className="text-caption text-ink-faint">{rotulo}</span>
              </span>
            ))}
          </span>
        </span>
      </span>
    </button>
  );
}
