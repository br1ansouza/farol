import { BatteryMedium, History, MessageCircle, X } from 'lucide-react';

import { Avatar } from '@/components/Avatar';
import { haQuanto, situacao } from '@/lib/estado';
import type { Aparelho } from '@/lib/grupo';

interface Props {
  aparelho: Aparelho;
  agora: number;
  aoFechar: () => void;
  aoVerHistorico: () => void;
  aoMandarRecado: () => void;
}

/** Quem foi tocado no mapa: a velocidade se está em movimento, ou onde está e há quanto tempo. */
export function CartaoDoAparelho({
  aparelho,
  agora,
  aoFechar,
  aoVerHistorico,
  aoMandarRecado,
}: Props) {
  const { titulo, detalhe } = situacao(aparelho.estado, agora, aparelho.pausado);
  const estado = aparelho.estado;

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
          onClick={aoFechar}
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
