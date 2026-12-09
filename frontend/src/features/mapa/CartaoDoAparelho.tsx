import { ArrowRight, BatteryMedium, History, MessageCircle, X } from 'lucide-react';
import { useState } from 'react';

import { Avatar } from '@/components/Avatar';
import { FolhaDePercursos } from '@/features/percursos/FolhaDePercursos';
import { mensagemDe } from '@/lib/acesso';
import {
  aPe,
  destaque,
  distancia,
  duracao,
  haQuanto,
  quandoFoi,
  situacao,
  velocidade,
} from '@/lib/estado';
import { type Aparelho, buscarTracado, type Percurso } from '@/lib/grupo';
import { mapa } from '@/lib/mapa';

interface Props {
  aparelho: Aparelho;
  agora: number;
  /** Os percursos deste aparelho, do mais recente para o mais antigo. */
  percursos: Percurso[];
  aoFechar: () => void;
  aoVerHistorico: () => void;
  aoMandarRecado: () => void;
}

/** Quem foi tocado no mapa: a velocidade ou onde está e há quanto tempo, e o último percurso. */
export function CartaoDoAparelho({
  aparelho,
  agora,
  percursos,
  aoFechar,
  aoVerHistorico,
  aoMandarRecado,
}: Props) {
  const { titulo, detalhe } = situacao(aparelho.estado, agora, aparelho.pausado);
  const estado = aparelho.estado;
  const [ultimoPercurso, ...anteriores] = percursos;
  const [noMapa, setNoMapa] = useState(false);
  const [verAnteriores, setVerAnteriores] = useState(false);
  const [erro, setErro] = useState<string | null>(null);

  const alternarPercurso = async (percurso: Percurso) => {
    setErro(null);
    if (noMapa) {
      mapa.definirTracado({ pontos: [] });
      setNoMapa(false);
      return;
    }
    try {
      mapa.definirTracado({ pontos: await buscarTracado(percurso.id) });
      setNoMapa(true);
    } catch (falha) {
      setErro(mensagemDe(falha));
    }
  };

  const fechar = () => {
    if (noMapa) mapa.definirTracado({ pontos: [] });
    aoFechar();
  };

  return (
    <div className="flex flex-col gap-4 px-5 pb-4">
      <div className="flex items-start gap-4">
        <Avatar
          aparelhoId={aparelho.id}
          nome={aparelho.nome}
          fotoHash={aparelho.foto_hash}
          tamanho={64}
        />
        <div className="min-w-0 flex-1">
          <p className="truncate text-caption text-ink-soft">
            {aparelho.nome}
            {aparelho.este && ' · você'}
          </p>
          <p className="font-semibold text-ink text-title tabular-nums">{titulo}</p>
          <p className="text-body text-ink-soft tabular-nums">{detalhe}</p>
        </div>
        <button
          type="button"
          aria-label="Fechar"
          onClick={fechar}
          className="-mt-1 -mr-3 flex size-12 shrink-0 items-center justify-center text-ink-soft active:opacity-70"
        >
          <X size={22} aria-hidden="true" />
        </button>
      </div>

      {estado && (
        <p className="flex items-center gap-4 border-hairline border-t pt-3 text-caption text-ink-soft tabular-nums">
          {estado.bateria !== null && (
            <span className="flex items-center gap-1.5">
              <BatteryMedium size={18} aria-hidden="true" />
              {estado.bateria}%
            </span>
          )}
          <span>Atualizado {haQuanto(estado.visto_em, agora)}</span>
        </p>
      )}

      {ultimoPercurso && (
        <button
          type="button"
          aria-pressed={noMapa}
          onClick={() => alternarPercurso(ultimoPercurso)}
          className="flex flex-col gap-3 rounded-2xl border border-hairline bg-surface p-4 text-left active:opacity-70 aria-pressed:border-ink"
        >
          <span className="flex items-baseline justify-between gap-3">
            <span className="text-caption text-ink-faint">
              Último percurso{aPe(ultimoPercurso) && ' · a pé'}
            </span>
            <span className="text-caption text-ink-soft tabular-nums">
              {quandoFoi(ultimoPercurso.inicio_em, agora)} · {noMapa ? 'no mapa' : 'ver no mapa'}
            </span>
          </span>
          {(ultimoPercurso.origem || ultimoPercurso.destino) && (
            <span className="flex items-center gap-2 text-body text-ink">
              <span className="min-w-0 truncate">{ultimoPercurso.origem ?? 'Outro lugar'}</span>
              <ArrowRight size={18} aria-hidden="true" className="shrink-0 text-ink-faint" />
              <span className="min-w-0 truncate">{ultimoPercurso.destino ?? 'Outro lugar'}</span>
            </span>
          )}
          <span className="grid grid-cols-4 gap-2">
            <Numero valor={duracao(ultimoPercurso.duracao_s)} rotulo="Duração" />
            <Numero valor={distancia(ultimoPercurso.distancia_m)} rotulo="Distância" />
            <Numero valor={velocidade(ultimoPercurso.velocidade_media_ms)} rotulo="Média" />
            <Numero {...destaque(ultimoPercurso)} />
          </span>
        </button>
      )}

      {anteriores.length > 0 && (
        <>
          <button
            type="button"
            aria-expanded={verAnteriores}
            onClick={() => setVerAnteriores(!verAnteriores)}
            className="-my-2 min-h-12 text-left text-caption text-ink-soft active:opacity-70"
          >
            {verAnteriores
              ? 'Esconder percursos anteriores'
              : `Ver percursos anteriores (${anteriores.length})`}
          </button>
          {verAnteriores && (
            <div className="max-h-[32dvh] overflow-y-auto">
              <FolhaDePercursos percursos={anteriores} aparelhos={[aparelho]} />
            </div>
          )}
        </>
      )}

      {erro && (
        <p role="alert" className="text-body text-ink">
          {erro}
        </p>
      )}

      <div className="grid grid-cols-2 gap-2">
        {!aparelho.este && (
          <button
            type="button"
            onClick={aoMandarRecado}
            className="flex min-h-12 items-center justify-center gap-2 rounded-lg bg-ink px-4 font-medium text-bg text-body active:opacity-70"
          >
            <MessageCircle size={18} aria-hidden="true" />
            Recado
          </button>
        )}
        {estado && (
          <button
            type="button"
            onClick={aoVerHistorico}
            className={`flex min-h-12 items-center justify-center gap-2 rounded-lg border border-hairline px-4 font-medium text-body text-ink active:opacity-70 ${aparelho.este ? 'col-span-2' : ''}`}
          >
            <History size={18} aria-hidden="true" />
            Histórico
          </button>
        )}
      </div>
    </div>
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
