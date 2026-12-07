export function App() {
  return (
    <main className="flex min-h-dvh flex-col px-5 pt-[calc(env(safe-area-inset-top)+20px)] pb-[calc(env(safe-area-inset-bottom)+20px)]">
      <header>
        <h1 className="font-semibold text-title text-ink">Farol</h1>
      </header>

      <section className="flex flex-1 flex-col items-start justify-center gap-2">
        <h2 className="font-medium text-body text-ink">Nenhum aparelho ainda</h2>
        <p className="max-w-[32ch] text-body text-ink-soft">
          Quando este aparelho entrar em um grupo, quem estiver nele aparece aqui.
        </p>
      </section>
    </main>
  );
}
