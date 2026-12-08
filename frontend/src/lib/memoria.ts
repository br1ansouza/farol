/**
 * Guarda em memória as últimas respostas de uma busca que não muda (ou muda
 * pouco), para não repetir a chamada ao servidor. Some quando o app fecha.
 */
export function criarMemoria<T>(maximo: number, validadeMs = Number.POSITIVE_INFINITY) {
  const itens = new Map<string, { em: number; valor: T }>();

  return {
    ler(chave: string, agora = Date.now()): T | undefined {
      const item = itens.get(chave);
      if (!item) return undefined;
      if (agora - item.em > validadeMs) {
        itens.delete(chave);
        return undefined;
      }
      return item.valor;
    },

    gravar(chave: string, valor: T, agora = Date.now()): T {
      // Regravar leva a chave para o fim da fila: quem sai é sempre o mais antigo.
      itens.delete(chave);
      itens.set(chave, { em: agora, valor });
      while (itens.size > maximo) {
        const maisAntiga = itens.keys().next().value;
        if (maisAntiga === undefined) break;
        itens.delete(maisAntiga);
      }
      return valor;
    },

    limpar() {
      itens.clear();
    },
  };
}
