import { useCallback, useEffect, useState } from 'react';

import { Botao } from '@/components/Botao';
import { Marca } from '@/components/Marca';
import { acesso } from '@/lib/acesso';

/** Pede biometria ou o bloqueio de tela antes de mostrar onde as pessoas estão. */
export function Bloqueio({ aoLiberar }: { aoLiberar: () => void }) {
  const [recusado, setRecusado] = useState(false);

  const pedir = useCallback(async () => {
    setRecusado(false);
    const { liberado } = await acesso.desbloquear();
    if (liberado) aoLiberar();
    else setRecusado(true);
  }, [aoLiberar]);

  useEffect(() => {
    void pedir();
  }, [pedir]);

  return (
    <main className="flex min-h-dvh flex-col px-5 pt-[calc(env(safe-area-inset-top)+20px)] pb-[calc(env(safe-area-inset-bottom)+24px)]">
      <h1>
        <Marca />
      </h1>
      <section className="flex flex-1 flex-col justify-center gap-2">
        <h2 className="font-medium text-body text-ink">Bloqueado</h2>
        <p className="max-w-[32ch] text-body text-ink-soft">
          Confirme com a digital, o rosto ou o bloqueio de tela para abrir.
        </p>
      </section>
      {recusado && (
        <Botao variante="principal" onClick={pedir}>
          Desbloquear
        </Botao>
      )}
    </main>
  );
}
