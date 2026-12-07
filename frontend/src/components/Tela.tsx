import type { ReactNode } from 'react';

interface Props {
  titulo: string;
  aoVoltar?: () => void;
  children: ReactNode;
}

export function Tela({ titulo, aoVoltar, children }: Props) {
  return (
    <main className="flex min-h-dvh flex-col gap-6 px-5 pt-[calc(env(safe-area-inset-top)+12px)] pb-[calc(env(safe-area-inset-bottom)+24px)]">
      <header className="flex min-h-12 items-center gap-2">
        {aoVoltar && (
          <button
            type="button"
            onClick={aoVoltar}
            className="-ml-3 min-h-12 px-3 text-body text-ink-soft active:opacity-70"
          >
            Voltar
          </button>
        )}
        <h1 className="font-semibold text-ink text-title">{titulo}</h1>
      </header>
      {children}
    </main>
  );
}

export function Aviso({ children }: { children: ReactNode }) {
  return (
    <p role="alert" className="rounded-lg border border-hairline px-4 py-3 text-body text-ink">
      {children}
    </p>
  );
}

export function Secao({ titulo, children }: { titulo: string; children: ReactNode }) {
  return (
    <section>
      <h2 className="pb-1 text-caption text-ink-faint uppercase tracking-wide">{titulo}</h2>
      <div className="divide-y divide-hairline border-hairline border-t">{children}</div>
    </section>
  );
}
