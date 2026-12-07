import {
  createContext,
  type ReactNode,
  useCallback,
  useContext,
  useEffect,
  useRef,
  useState,
} from 'react';

const DURACAO_MS = 3200;

const Contexto = createContext<(texto: string) => void>(() => undefined);

/** Confirmação curta de que uma ação deu certo: "Lugar criado", "Convite gerado". */
export function useAvisar() {
  return useContext(Contexto);
}

export function Avisos({ children }: { children: ReactNode }) {
  const [texto, setTexto] = useState<string | null>(null);
  const temporizador = useRef<number | undefined>(undefined);

  const avisar = useCallback((novo: string) => {
    window.clearTimeout(temporizador.current);
    setTexto(novo);
    temporizador.current = window.setTimeout(() => setTexto(null), DURACAO_MS);
  }, []);

  useEffect(() => () => window.clearTimeout(temporizador.current), []);

  return (
    <Contexto.Provider value={avisar}>
      {children}
      <div
        aria-live="polite"
        className="pointer-events-none fixed inset-x-0 top-[calc(env(safe-area-inset-top)+16px)] z-50 flex justify-center px-5"
      >
        {texto && (
          <p className="aviso rounded-full border border-hairline bg-ink px-4 py-2.5 font-medium text-bg text-caption shadow-lg">
            {texto}
          </p>
        )}
      </div>
    </Contexto.Provider>
  );
}
