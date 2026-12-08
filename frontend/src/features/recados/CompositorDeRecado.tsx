import { X } from 'lucide-react';
import { useState } from 'react';

import { useAvisar } from '@/components/Avisos';
import { acesso, mensagemDe } from '@/lib/acesso';
import { type Aparelho, enviarRecado } from '@/lib/grupo';

interface Props {
  para: Aparelho;
  aoFechar: () => void;
}

// Só recados prontos, sem campo de texto: o Farol não é um app de conversa.
const PRONTOS = [
  'Oi 👋',
  'Te amo ❤️',
  '🤨',
  'Cheguei 🏠',
  'Tô indo',
  'Me liga 📞',
  'Tudo bem?',
  '😂',
  'Cuidado ⚠️',
  '👍',
];

/** Recado pronto para uma pessoa do grupo: arrasta para o lado, toca e está enviado. */
export function CompositorDeRecado({ para, aoFechar }: Props) {
  const [enviando, setEnviando] = useState(false);
  const [erro, setErro] = useState<string | null>(null);
  const avisar = useAvisar();

  const enviar = async (recado: string) => {
    setErro(null);
    setEnviando(true);
    try {
      await enviarRecado(para.id, recado);
      // No navegador não há o que vibrar; o envio não depende disso.
      acesso.vibrarAoEnviar().catch(() => undefined);
      avisar(`Recado enviado para ${para.nome}`);
      aoFechar();
    } catch (falha) {
      setErro(mensagemDe(falha));
      setEnviando(false);
    }
  };

  return (
    <div className="flex flex-col gap-3 pt-3 pb-4">
      <div className="flex items-center justify-between gap-3 pr-2 pl-5">
        <p className="min-w-0 truncate text-body text-ink-soft">
          Recado para <span className="font-medium text-ink">{para.nome}</span>
        </p>
        <button
          type="button"
          aria-label="Cancelar recado"
          onClick={aoFechar}
          className="flex size-12 shrink-0 items-center justify-center text-ink-soft active:opacity-70"
        >
          <X size={22} aria-hidden="true" />
        </button>
      </div>

      {/* Carrossel: uma linha só, que rola para o lado e encaixa em cada recado. */}
      <ul className="flex snap-x snap-mandatory gap-2 overflow-x-auto scroll-px-5 px-5 pb-1">
        {PRONTOS.map((pronto) => (
          <li key={pronto} className="shrink-0 snap-start">
            <button
              type="button"
              disabled={enviando}
              onClick={() => enviar(pronto)}
              className="flex h-20 min-w-24 items-center justify-center rounded-2xl border border-hairline bg-surface px-5 font-medium text-body text-ink active:opacity-70 disabled:opacity-40"
            >
              {pronto}
            </button>
          </li>
        ))}
      </ul>

      {erro && (
        <p role="alert" className="px-5 text-body text-ink">
          {erro}
        </p>
      )}
    </div>
  );
}
