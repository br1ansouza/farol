import { Socket } from 'phoenix';

import { api } from './acesso';
import type { EstadoDoAparelho } from './grupo';

interface Ouvintes {
  aoMudarEstado: (id: string, estado: EstadoDoAparelho) => void;
  aoPausar: (id: string, pausado: boolean) => void;
  aoSairAparelho: (id: string) => void;
  aoTerminarPercurso: () => void;
  aoChegarRecado: () => void;
}

const RECONEXAO_MS = [1000, 3000, 8000, 20000];

/**
 * Canal do grupo, aberto só enquanto alguém está olhando. Cada conexão usa um
 * token novo de vida curta, tirado de uma requisição assinada pelo aparelho.
 */
export function acompanharGrupo(servidor: string, ouvintes: Ouvintes): () => void {
  let socket: Socket | null = null;
  let tentativa = 0;
  let espera: number | undefined;
  let encerrado = false;

  const desligar = () => {
    window.clearTimeout(espera);
    socket?.disconnect();
    socket = null;
  };

  const reagendar = () => {
    if (encerrado || document.visibilityState !== 'visible') return;
    const atraso = RECONEXAO_MS[Math.min(tentativa, RECONEXAO_MS.length - 1)];
    tentativa += 1;
    espera = window.setTimeout(() => void ligar(), atraso);
  };

  const ligar = async () => {
    desligar();
    if (encerrado || document.visibilityState !== 'visible') return;

    let credencial: { token: string; topico: string; caixa: string };
    try {
      credencial = await api<{ token: string; topico: string; caixa: string }>(
        'POST',
        '/api/socket',
      );
    } catch {
      reagendar();
      return;
    }
    if (encerrado) return;

    const novo = new Socket(`${servidor.replace(/^http/, 'ws')}/socket`, {
      params: { token: credencial.token },
      // O token vale uma conexão: reconectar exige buscar outro, então isso fica com este módulo.
      reconnectAfterMs: () => 3_600_000,
    });
    novo.onOpen(() => {
      tentativa = 0;
    });
    novo.onClose(() => {
      if (socket === novo) reagendar();
    });

    const canal = novo.channel(credencial.topico);
    canal.on('estado', ({ id, ...estado }: EstadoDoAparelho & { id: string }) =>
      ouvintes.aoMudarEstado(id, estado),
    );
    canal.on('pausa', ({ id, pausado }: { id: string; pausado: boolean }) =>
      ouvintes.aoPausar(id, pausado),
    );
    canal.on('aparelho_saiu', ({ id }: { id: string }) => ouvintes.aoSairAparelho(id));
    canal.on('percurso', () => ouvintes.aoTerminarPercurso());

    // A caixa só avisa que chegou recado; o texto vem por requisição assinada.
    const caixa = novo.channel(credencial.caixa);
    caixa.on('mensagem', () => ouvintes.aoChegarRecado());

    socket = novo;
    novo.connect();
    canal.join();
    caixa.join();
  };

  const aoMudarVisibilidade = () => {
    if (document.visibilityState === 'visible') {
      tentativa = 0;
      void ligar();
    } else {
      // Em segundo plano o socket fecha: nada fica aberto sem ninguém olhando.
      desligar();
    }
  };

  document.addEventListener('visibilitychange', aoMudarVisibilidade);
  void ligar();

  return () => {
    encerrado = true;
    document.removeEventListener('visibilitychange', aoMudarVisibilidade);
    desligar();
  };
}
