import { Send } from 'lucide-react';
import { type FormEvent, useState } from 'react';

import { Avatar } from '@/components/Avatar';
import { useAvisar } from '@/components/Avisos';
import { Botao } from '@/components/Botao';
import { mensagemDe } from '@/lib/acesso';
import { type Aparelho, enviarRecado } from '@/lib/grupo';

interface Props {
  para: Aparelho;
  aoFechar: () => void;
}

const MAXIMO = 60;

// Um toque e está enviado; o campo de texto é para o que não está na lista.
const PRONTOS = [
  'Oi 👋',
  'Te amo ❤️',
  '🤨',
  'Cheguei 🏠',
  'Tô indo',
  'Me liga 📞',
  'Tudo bem?',
  '😂',
];

/** Recado curto para uma pessoa do grupo. Chega como notificação no aparelho dela. */
export function CompositorDeRecado({ para, aoFechar }: Props) {
  const [texto, setTexto] = useState('');
  const [enviando, setEnviando] = useState(false);
  const [erro, setErro] = useState<string | null>(null);
  const avisar = useAvisar();

  const enviar = async (recado: string) => {
    setErro(null);
    setEnviando(true);
    try {
      await enviarRecado(para.id, recado);
      avisar(`Recado enviado para ${para.nome}`);
      aoFechar();
    } catch (falha) {
      setErro(mensagemDe(falha));
      setEnviando(false);
    }
  };

  const aoEnviarTexto = (evento: FormEvent) => {
    evento.preventDefault();
    if (texto.trim()) void enviar(texto.trim());
  };

  return (
    <div className="flex flex-col gap-4 px-5 pt-4 pb-4">
      <div className="flex items-center gap-3">
        <Avatar aparelhoId={para.id} nome={para.nome} fotoHash={para.foto_hash} tamanho={40} />
        <div className="min-w-0 flex-1">
          <p className="truncate font-medium text-body text-ink">Recado para {para.nome}</p>
          <p className="text-caption text-ink-faint">
            Aparece como notificação no aparelho de quem recebe.
          </p>
        </div>
      </div>

      <div className="flex flex-wrap gap-2">
        {PRONTOS.map((pronto) => (
          <button
            key={pronto}
            type="button"
            disabled={enviando}
            onClick={() => enviar(pronto)}
            className="min-h-12 rounded-full border border-hairline bg-surface px-4 text-body text-ink active:opacity-70 disabled:opacity-40"
          >
            {pronto}
          </button>
        ))}
      </div>

      <form onSubmit={aoEnviarTexto} className="flex items-center gap-2">
        <label className="min-w-0 flex-1">
          <span className="sr-only">Escrever recado</span>
          <input
            value={texto}
            onChange={(e) => setTexto(e.target.value)}
            maxLength={MAXIMO}
            placeholder="Escrever um recado curto"
            autoComplete="off"
            className="min-h-12 w-full rounded-full border border-hairline bg-surface px-4 text-body text-ink placeholder:text-ink-faint"
          />
        </label>
        <button
          type="submit"
          aria-label="Enviar recado"
          disabled={enviando || !texto.trim()}
          className="flex size-12 shrink-0 items-center justify-center rounded-full bg-ink text-bg active:opacity-70 disabled:opacity-40"
        >
          <Send size={20} aria-hidden="true" />
        </button>
      </form>

      {erro && (
        <p role="alert" className="text-body text-ink">
          {erro}
        </p>
      )}

      <Botao disabled={enviando} onClick={aoFechar}>
        Cancelar
      </Botao>
    </div>
  );
}
