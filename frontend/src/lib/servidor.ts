import { useSyncExternalStore } from 'react';

/**
 * O servidor roda em hospedagem gratuita, que entra em repouso sem uso. A
 * primeira chamada depois disso demora: em vez de parecer travado, o app diz
 * o que está acontecendo.
 */
export type EstadoDoServidor = 'pronto' | 'acordando' | 'indisponivel';

// Chamada mais lenta que isso já merece explicação.
const LENTIDAO_MS = 4000;
// Acordar leva até cerca de um minuto; passou muito disso, é outro problema.
const TEMPO_PARA_ACORDAR_MS = 90_000;

let estado: EstadoDoServidor = 'pronto';
let primeiraFalhaEm: number | null = null;
const ouvintes = new Set<() => void>();

function mudar(novo: EstadoDoServidor) {
  if (novo === estado) return;
  estado = novo;
  for (const ouvinte of ouvintes) ouvinte();
}

function sucesso() {
  primeiraFalhaEm = null;
  mudar('pronto');
}

function falha(agora = Date.now()) {
  primeiraFalhaEm ??= agora;
  mudar(agora - primeiraFalhaEm < TEMPO_PARA_ACORDAR_MS ? 'acordando' : 'indisponivel');
}

/** Acompanha uma chamada ao servidor e atualiza o estado conforme ela anda. */
export async function acompanhar<T>(
  chamada: Promise<T>,
  semConexao: (erro: unknown) => boolean,
): Promise<T> {
  const lenta = window.setTimeout(() => {
    if (estado === 'pronto') mudar('acordando');
  }, LENTIDAO_MS);

  try {
    const resposta = await chamada;
    sucesso();
    return resposta;
  } catch (erro) {
    if (semConexao(erro)) falha();
    else sucesso();
    throw erro;
  } finally {
    window.clearTimeout(lenta);
  }
}

export function useEstadoDoServidor(): EstadoDoServidor {
  return useSyncExternalStore(
    (ouvinte) => {
      ouvintes.add(ouvinte);
      return () => ouvintes.delete(ouvinte);
    },
    () => estado,
  );
}

/** Só para teste: volta ao estado inicial. */
export function reiniciar() {
  estado = 'pronto';
  primeiraFalhaEm = null;
}

export const paraTeste = { falha, sucesso, estadoAtual: () => estado };
