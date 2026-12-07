import { useEffect, useState } from 'react';

import { Botao } from '@/components/Botao';
import { Secao } from '@/components/Tela';
import { mensagemDe } from '@/lib/acesso';
import { atualizacao, type Verificacao } from '@/lib/atualizacao';

type Situacao = 'parado' | 'procurando' | 'baixando';

const data = new Intl.DateTimeFormat('pt-BR', {
  day: '2-digit',
  month: '2-digit',
  hour: '2-digit',
  minute: '2-digit',
});

/** Procura versão nova na release do GitHub e instala por cima, sem sair do app. */
export function Atualizacao() {
  const [instalada, setInstalada] = useState('');
  const [resultado, setResultado] = useState<Verificacao | null>(null);
  const [situacao, setSituacao] = useState<Situacao>('parado');
  const [aviso, setAviso] = useState<string | null>(null);

  useEffect(() => {
    void atualizacao.versao().then(({ versaoInstalada }) => setInstalada(versaoInstalada));
  }, []);

  const executar = async (qual: Situacao, acao: () => Promise<void>) => {
    setAviso(null);
    setSituacao(qual);
    try {
      await acao();
    } catch (falha) {
      setAviso(mensagemDe(falha));
    } finally {
      setSituacao('parado');
    }
  };

  const procurar = () =>
    executar('procurando', async () => setResultado(await atualizacao.verificar()));
  const instalar = () => executar('baixando', () => atualizacao.baixarEInstalar());

  return (
    <Secao titulo="App">
      <div className="flex min-h-14 items-center justify-between gap-4 py-2">
        <span className="text-body text-ink-soft">Versão {instalada}</span>
        <Botao disabled={situacao !== 'parado'} onClick={procurar}>
          {situacao === 'procurando' ? 'Procurando' : 'Procurar atualização'}
        </Botao>
      </div>

      {resultado && !resultado.disponivel && (
        <p className="py-3 text-body text-ink-soft">
          Este aparelho já está na versão mais recente.
        </p>
      )}

      {resultado?.disponivel && (
        <div className="flex min-h-14 items-center justify-between gap-4 py-2">
          <span className="text-body text-ink">
            Versão {resultado.versaoPublicada}
            <span className="block text-caption text-ink-faint">
              Publicada em {data.format(new Date(resultado.publicadaEm))}
            </span>
          </span>
          <Botao variante="principal" disabled={situacao !== 'parado'} onClick={instalar}>
            {situacao === 'baixando' ? 'Baixando' : 'Instalar'}
          </Botao>
        </div>
      )}

      {aviso && <p className="py-3 text-body text-ink">{aviso}</p>}
    </Secao>
  );
}
