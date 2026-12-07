import { useState } from 'react';

import { Diagnostico } from '@/features/diagnostico/Diagnostico';

type Tela = 'inicio' | 'diagnostico';

export function App() {
  const [tela, setTela] = useState<Tela>('inicio');

  if (tela === 'diagnostico') {
    return <Diagnostico aoVoltar={() => setTela('inicio')} />;
  }

  return (
    <main className="flex min-h-dvh flex-col px-5 pt-[calc(env(safe-area-inset-top)+20px)] pb-[calc(env(safe-area-inset-bottom)+12px)]">
      <header>
        <h1 className="font-semibold text-ink text-title">Farol</h1>
      </header>

      <section className="flex flex-1 flex-col items-start justify-center gap-2">
        <h2 className="font-medium text-body text-ink">Nenhum aparelho ainda</h2>
        <p className="max-w-[32ch] text-body text-ink-soft">
          Quando este aparelho entrar em um grupo, quem estiver nele aparece aqui.
        </p>
      </section>

      <footer>
        <button
          type="button"
          onClick={() => setTela('diagnostico')}
          className="-ml-3 min-h-12 px-3 text-body text-ink-soft active:opacity-70"
        >
          Diagnóstico
        </button>
      </footer>
    </main>
  );
}
