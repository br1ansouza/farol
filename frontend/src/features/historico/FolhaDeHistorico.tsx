import { Route, X } from 'lucide-react';
import { useEffect, useMemo, useRef, useState } from 'react';

import { Avatar } from '@/components/Avatar';
import { Botao } from '@/components/Botao';
import { mensagemDe } from '@/lib/acesso';
import { type Aparelho, buscarHistorico, type PercursoDoDia } from '@/lib/grupo';
import { emOrdem, montarLinhaDoTempo, type Parada, resumirDia } from '@/lib/historico';
import { mapa } from '@/lib/mapa';

import { FaixaDeDias } from './FaixaDeDias';
import { LinhaDoTempo } from './LinhaDoTempo';
import { ResumoDoDia } from './ResumoDoDia';

interface Props {
  aparelho: Aparelho;
  /** O relógio da tela, para o que é dito em relação a agora. */
  agora: number;
  aoVoltar: () => void;
}

const DIAS_PADRAO = 10;
const ZOOM_NA_PARADA = 16;
// Com uma viagem em andamento, o dia de hoje é buscado de novo neste intervalo.
const ATUALIZACAO_MS = 45_000;

const porExtenso = new Intl.DateTimeFormat('pt-BR', {
  weekday: 'long',
  day: 'numeric',
  month: 'long',
});

/** Começo do dia local, `atras` dias antes de hoje. */
function inicioDoDia(atras: number): Date {
  const dia = new Date();
  dia.setHours(0, 0, 0, 0);
  dia.setDate(dia.getDate() - atras);
  return dia;
}

/**
 * O histórico de um aparelho: o filtro de dia em cima, o resumo do dia e a
 * linha do tempo dele, viagem por viagem. No mapa ficam as viagens do dia;
 * tocar em uma a destaca.
 */
export function FolhaDeHistorico({ aparelho, agora, aoVoltar }: Props) {
  const [atras, setAtras] = useState(0);
  const [dias, setDias] = useState(DIAS_PADRAO);
  // O dia que está na tela. Nulo enquanto outro dia é buscado.
  const [dia, setDia] = useState<{ atras: number; percursos: PercursoDoDia[] } | null>(null);
  const [erro, setErro] = useState<string | null>(null);
  const [escolhido, setEscolhido] = useState<string | null>(null);
  // Cada pedido de busca: tentar de novo depois de um erro, ou a volta do relógio.
  const [pedido, setPedido] = useState(0);
  // Para que lado o dia novo entra: os mais antigos ficam à direita na faixa.
  const [sentido, setSentido] = useState<'direita' | 'esquerda'>('direita');
  const rolagem = useRef<HTMLDivElement>(null);
  const enquadrado = useRef('');

  const hoje = atras === 0;
  // O que se sabe do dia de hoje: a última posição do aparelho e o último pedido.
  // Posição nova pode ter mudado a viagem em andamento.
  const marca = `${aparelho.estado?.visto_em ?? ''}#${pedido}`;

  useEffect(() => {
    let ativo = true;
    setErro(null);
    // Trocar de dia limpa a tela; buscar de novo o mesmo dia, não.
    setDia((atual) => (atual?.atras === atras ? atual : null));

    buscarHistorico(aparelho.id, inicioDoDia(atras), inicioDoDia(atras - 1), marca)
      .then((historico) => {
        if (!ativo) return;
        setDias(historico.dias);
        setDia({ atras, percursos: emOrdem(historico.percursos) });
      })
      .catch((falha) => {
        if (ativo) setErro(mensagemDe(falha));
      });

    return () => {
      ativo = false;
    };
  }, [aparelho.id, atras, marca]);

  const emAndamento = dia?.percursos.some((percurso) => percurso.em_andamento) ?? false;
  useEffect(() => {
    if (!hoje || !emAndamento) return;
    const relogio = window.setInterval(() => setPedido((n) => n + 1), ATUALIZACAO_MS);
    return () => window.clearInterval(relogio);
  }, [hoje, emAndamento]);

  // No mapa, as viagens do dia. A câmera só vai até elas quando o dia ou a viagem
  // escolhida mudam: uma busca de rotina não tira o mapa de onde a pessoa o deixou.
  useEffect(() => {
    if (!dia) return;
    const visto = `${dia.atras}|${escolhido}`;
    mapa.definirPercursos({
      percursos: dia.percursos.map(({ id, pontos }) => ({ id, pontos })),
      escolhido,
      enquadrar: enquadrado.current !== visto,
    });
    enquadrado.current = visto;
  }, [dia, escolhido]);

  // Saiu do histórico: as viagens saem do mapa.
  useEffect(() => () => mapa.definirPercursos({ percursos: [] }), []);

  const itens = useMemo(() => (dia ? montarLinhaDoTempo(dia.percursos) : []), [dia]);
  const resumo = useMemo(() => resumirDia(dia?.percursos ?? []), [dia]);

  const escolherDia = (novo: number) => {
    if (novo === atras) return;
    setSentido(novo > atras ? 'direita' : 'esquerda');
    setEscolhido(null);
    setAtras(novo);
    rolagem.current?.scrollTo({ top: 0 });
  };

  const mostrarParada = ({ ponto }: Parada) => {
    if (ponto) mapa.focar({ lon: ponto[0], lat: ponto[1], zoom: ZOOM_NA_PARADA });
  };

  return (
    <div className="flex min-h-0 flex-1 flex-col">
      <header className="flex items-center gap-3 px-5 pt-4">
        <Avatar
          aparelhoId={aparelho.id}
          nome={aparelho.nome}
          fotoHash={aparelho.foto_hash}
          tamanho={40}
        />
        <div className="min-w-0 flex-1">
          <h2 className="truncate font-semibold text-body text-ink">{aparelho.nome}</h2>
          <p className="truncate text-caption text-ink-soft first-letter:uppercase">
            {porExtenso.format(inicioDoDia(atras))}
          </p>
        </div>
        <button
          type="button"
          aria-label="Fechar histórico"
          onClick={aoVoltar}
          className="-mr-3 flex size-12 shrink-0 items-center justify-center text-ink-soft transition-opacity duration-150 active:opacity-60"
        >
          <X size={22} aria-hidden="true" />
        </button>
      </header>

      <div className="px-5 pt-3 pb-1">
        <FaixaDeDias dias={dias} atras={atras} aoEscolher={escolherDia} />
      </div>

      {/* O que rola some aos poucos ao passar por baixo da faixa de dias, em vez de ser cortado. */}
      <div
        ref={rolagem}
        className="min-h-0 flex-1 overflow-y-auto overscroll-contain px-5 pt-4 [mask-image:linear-gradient(to_bottom,transparent,black_16px)]"
      >
        {erro ? (
          <div role="alert" className="flex animate-subir flex-col items-start gap-3 py-4">
            <p className="text-body text-ink">{erro}</p>
            <Botao onClick={() => setPedido((n) => n + 1)}>Tentar de novo</Botao>
          </div>
        ) : !dia ? (
          <Esperando />
        ) : dia.percursos.length === 0 ? (
          <div className="flex animate-subir flex-col items-center gap-3 px-4 pt-6 pb-10 text-center">
            <span className="flex size-14 items-center justify-center rounded-full bg-surface text-ink-soft">
              <Route size={24} aria-hidden="true" />
            </span>
            <p className="font-medium text-body text-ink">Nenhuma viagem neste dia</p>
            <p className="max-w-[32ch] text-caption text-ink-soft">
              {hoje
                ? 'Elas aparecem aqui sozinhas, a pé ou de veículo, quando o aparelho sai do lugar.'
                : 'O aparelho não registrou deslocamento.'}
            </p>
          </div>
        ) : (
          // A chave refaz o bloco a cada dia: é o que dispara a entrada de novo.
          <div key={dia.atras} className="flex flex-col gap-5">
            <div
              data-sentido={sentido}
              className="animate-da-direita data-[sentido=esquerda]:animate-da-esquerda"
            >
              <ResumoDoDia resumo={resumo} />
            </div>
            <LinhaDoTempo
              itens={itens}
              escolhido={escolhido}
              agora={hoje ? agora : null}
              aoEscolher={({ id }) => setEscolhido((atual) => (atual === id ? null : id))}
              aoTocarParada={mostrarParada}
            />
          </div>
        )}
      </div>
    </div>
  );
}

/**
 * O contorno do que vem: só aparece se a busca demorar, para um dia que já
 * estava guardado não piscar.
 */
function Esperando() {
  return (
    <div
      role="status"
      aria-label="Buscando o dia"
      className="flex animate-subir flex-col gap-5 [animation-delay:160ms]"
    >
      <div className="grid animate-respirar grid-cols-3 gap-2">
        {[0, 1, 2].map((bloco) => (
          <span key={bloco} className="h-12 rounded-xl bg-surface" />
        ))}
      </div>
      <div className="flex animate-respirar flex-col gap-2">
        {[0, 1, 2].map((bloco) => (
          <span key={bloco} className="ml-8 h-[4.5rem] rounded-2xl bg-surface" />
        ))}
      </div>
    </div>
  );
}
