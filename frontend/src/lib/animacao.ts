import { useEffect, useRef, useState } from 'react';

/** Quem pediu ao sistema para reduzir animação não vê nada se mexer. */
export const semMovimento = () => window.matchMedia('(prefers-reduced-motion: reduce)').matches;

/**
 * Leva um número até `alvo` aos poucos, para o total do dia crescer na tela em
 * vez de trocar de uma vez. Começa em zero e, depois, de onde estava.
 */
export function useContagem(alvo: number, duracaoMs = 700): number {
  const [valor, setValor] = useState(0);
  const atual = useRef(0);

  useEffect(() => {
    if (semMovimento()) {
      atual.current = alvo;
      setValor(alvo);
      return;
    }

    const de = atual.current;
    const inicio = performance.now();
    let quadro = requestAnimationFrame(function passo(agora) {
      const tempo = Math.min((agora - inicio) / duracaoMs, 1);
      // Chega devagar: a maior parte da subida acontece no começo.
      atual.current = de + (alvo - de) * (1 - (1 - tempo) ** 3);
      setValor(atual.current);
      if (tempo < 1) quadro = requestAnimationFrame(passo);
    });

    return () => cancelAnimationFrame(quadro);
  }, [alvo, duracaoMs]);

  return valor;
}
