import { Capacitor } from '@capacitor/core';
import { useEffect, useState } from 'react';

import { acesso } from '@/lib/acesso';
import { inicial } from '@/lib/estado';

interface Props {
  aparelhoId: string;
  nome: string;
  fotoHash: string | null;
  tamanho?: number;
}

export function Avatar({ aparelhoId, nome, fotoHash, tamanho = 44 }: Props) {
  const [endereco, setEndereco] = useState<string | null>(null);

  useEffect(() => {
    setEndereco(null);
    if (!fotoHash) return;

    let ativo = true;
    acesso
      .foto({ aparelhoId, hash: fotoHash, tamanho: tamanho > 96 ? 'media' : 'pequena' })
      .then(({ caminho }) => {
        if (ativo) setEndereco(Capacitor.convertFileSrc(caminho));
      })
      // Sem foto disponível o avatar fica na inicial; não é erro para a pessoa resolver.
      .catch(() => undefined);
    return () => {
      ativo = false;
    };
  }, [aparelhoId, fotoHash, tamanho]);

  const estilo = { width: tamanho, height: tamanho, fontSize: tamanho * 0.42 };

  return endereco ? (
    <img
      src={endereco}
      alt=""
      style={estilo}
      className="shrink-0 rounded-full border border-hairline object-cover"
    />
  ) : (
    <span
      aria-hidden="true"
      style={estilo}
      className="flex shrink-0 items-center justify-center rounded-full border border-hairline bg-surface font-medium text-ink"
    >
      {inicial(nome)}
    </span>
  );
}
