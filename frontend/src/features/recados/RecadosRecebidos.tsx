import { MessageCircle, X } from 'lucide-react';

import type { Recado } from '@/lib/grupo';

interface Props {
  recados: Recado[];
  aoResponder: (aparelhoId: string) => void;
  aoFechar: (id: string) => void;
}

/** Recados que chegaram com o app aberto: ficam na tela até a pessoa fechar ou responder. */
export function RecadosRecebidos({ recados, aoResponder, aoFechar }: Props) {
  if (recados.length === 0) return null;

  return (
    <ul className="flex flex-col gap-2">
      {recados.map((recado) => (
        <li
          key={recado.id}
          role="status"
          className="aviso flex items-start gap-3 rounded-2xl border border-hairline bg-bg px-4 py-3 shadow-lg"
        >
          <MessageCircle size={20} aria-hidden="true" className="mt-0.5 shrink-0 text-ink-soft" />
          <div className="min-w-0 flex-1">
            <p className="truncate text-caption text-ink-soft">{recado.de ?? 'Alguém do grupo'}</p>
            <p className="break-words font-medium text-body text-ink">{recado.texto}</p>
            {!recado.automatica && (
              <button
                type="button"
                onClick={() => aoResponder(recado.de_id)}
                className="-ml-1 min-h-12 px-1 text-body text-ink-soft active:opacity-70"
              >
                Responder
              </button>
            )}
          </div>
          <button
            type="button"
            aria-label="Fechar recado"
            onClick={() => aoFechar(recado.id)}
            className="-mt-2 -mr-3 flex size-12 shrink-0 items-center justify-center text-ink-soft active:opacity-70"
          >
            <X size={20} aria-hidden="true" />
          </button>
        </li>
      ))}
    </ul>
  );
}
