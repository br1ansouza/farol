import { useCallback, useEffect, useState } from 'react';

import { Tela } from '@/components/Tela';
import { ForaDoGrupo } from '@/lib/acesso';
import { buscarGrupo, type Grupo, grupoEmCache } from '@/lib/grupo';

import { Perfil } from './Perfil';

interface Props {
  aoVoltar: () => void;
  aoSairDoGrupo: () => void;
}

/** Perfil deste aparelho, aberto direto pelo menu. Abre com o que já está em cache. */
export function TelaDePerfil({ aoVoltar, aoSairDoGrupo }: Props) {
  const [grupo, setGrupo] = useState<Grupo | null>(grupoEmCache);

  const atualizar = useCallback(async () => {
    try {
      setGrupo(await buscarGrupo());
    } catch (falha) {
      if (falha instanceof ForaDoGrupo) aoSairDoGrupo();
      else throw falha;
    }
  }, [aoSairDoGrupo]);

  useEffect(() => {
    // Sem conexão o perfil em cache continua na tela; o aviso do servidor explica.
    atualizar().catch(() => undefined);
  }, [atualizar]);

  const este = grupo?.aparelhos.find((aparelho) => aparelho.este);
  if (!este) {
    return (
      <Tela titulo="Este aparelho" aoVoltar={aoVoltar}>
        <p className="text-body text-ink-soft">Buscando o perfil deste aparelho.</p>
      </Tela>
    );
  }

  return <Perfil aparelho={este} aoVoltar={aoVoltar} aoMudar={atualizar} />;
}
