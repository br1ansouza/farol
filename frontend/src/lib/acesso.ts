import { Capacitor, type PluginListenerHandle, registerPlugin } from '@capacitor/core';

import { SERVIDOR } from './config';
import type { Recado } from './grupo';
import { acompanhar } from './servidor';

export interface EstadoDoAcesso {
  membro: boolean;
  servidor: string | null;
  nomeSugerido: string;
  convite: string | null;
  /** A tela que uma notificação pediu para abrir, depois do desbloqueio. */
  abrir: TelaPedida | null;
}

/** As telas que uma notificação sabe pedir. */
export type TelaPedida = 'resumo';

interface Entrada {
  chave: string | null;
  nomeDoGrupo: string;
}

interface FarolAcessoPlugin {
  estado(): Promise<EstadoDoAcesso>;
  criarGrupo(opcoes: {
    urlDoServidor: string;
    nomeDoGrupo: string;
    nomeDoAparelho: string;
  }): Promise<Entrada>;
  entrar(opcoes: {
    urlDoServidor: string;
    chave: string;
    nomeDoAparelho: string;
  }): Promise<Entrada>;
  requisitar(opcoes: {
    metodo: 'GET' | 'POST' | 'PUT' | 'DELETE';
    caminho: string;
    corpo?: string;
  }): Promise<{ status: number; corpo: string }>;
  foto(opcoes: {
    aparelhoId: string;
    hash: string;
    tamanho: 'pequena' | 'media';
  }): Promise<{ caminho: string }>;
  sair(): Promise<void>;
  compartilhar(opcoes: { texto: string }): Promise<void>;
  desbloquear(): Promise<{ liberado: boolean; semBloqueio: boolean }>;
  /**
   * Busca os recados pendentes em código nativo. Cada um vira notificação do
   * Android e chega aqui pelo evento `recados`, uma vez só.
   */
  conferirRecados(): Promise<void>;
  /** Toque curto no aparelho de quem acabou de enviar um recado. */
  vibrarAoEnviar(): Promise<void>;
  addListener(
    evento: 'conviteAberto',
    aoReceber: (dados: { link: string }) => void,
  ): Promise<PluginListenerHandle>;
  addListener(
    evento: 'abrirTela',
    aoReceber: (dados: { tela: TelaPedida }) => void,
  ): Promise<PluginListenerHandle>;
  addListener(
    evento: 'recados',
    aoReceber: (dados: { mensagens: Recado[] }) => void,
  ): Promise<PluginListenerHandle>;
}

export const acesso = registerPlugin<FarolAcessoPlugin>('FarolAcesso');

export const noAparelho = Capacitor.getPlatform() === 'android';

/** O aparelho deixou de fazer parte do grupo (removido por outro ou pelo servidor). */
export class ForaDoGrupo extends Error {}

function codigoDe(erro: unknown): string | undefined {
  return typeof erro === 'object' && erro !== null && 'code' in erro
    ? String((erro as { code: unknown }).code)
    : undefined;
}

export function mensagemDe(erro: unknown): string {
  return erro instanceof Error && erro.message ? erro.message : 'Não foi possível concluir.';
}

/** Chamada assinada à API, feita pelo código nativo. */
export async function api<T>(
  metodo: 'GET' | 'POST' | 'PUT' | 'DELETE',
  caminho: string,
  corpo?: unknown,
): Promise<T> {
  let resposta: { status: number; corpo: string };
  try {
    resposta = await acompanhar(
      acesso.requisitar({
        metodo,
        caminho,
        corpo: corpo === undefined ? undefined : JSON.stringify(corpo),
      }),
      (erro) => codigoDe(erro) === 'SEM_CONEXAO',
    );
  } catch (erro) {
    const codigo = codigoDe(erro);
    if (codigo === 'REMOVIDO' || codigo === 'FORA_DE_GRUPO')
      throw new ForaDoGrupo(mensagemDe(erro));
    throw erro;
  }

  if (resposta.status < 200 || resposta.status > 299) {
    throw new Error(
      resposta.status === 404 ? 'Não encontrado.' : 'O servidor não conseguiu atender agora.',
    );
  }
  return (resposta.corpo ? JSON.parse(resposta.corpo) : undefined) as T;
}

/**
 * O convite é um endereço comum, que vira link em qualquer conversa. Com o app
 * instalado ele abre a tela de entrada; sem o app, a página leva ao download.
 */
export function montarConvite(chave: string, servidor: string = SERVIDOR): string {
  // A chave vai no fragmento: o navegador não a envia e ela não aparece em log.
  return `${servidor}/entrar#${chave}`;
}

const CHAVE = /^[A-Za-z0-9_-]{43}$/;
// O link do convite, o formato antigo (farol://entrar#chave) e o que a página do
// convite repassa ao app (farol://entrar?c=chave).
const LINK = /(?:farol:\/\/entrar|https?:\/\/[^\s/]+\/entrar)\S*/;

/**
 * Tira a chave do grupo de um convite colado ou aberto por link. Aceita a chave
 * sozinha ou dentro de uma mensagem. O conteúdo é dado não confiável: o endereço
 * do servidor nunca vem do convite.
 */
export function lerConvite(texto: string): string | null {
  const limpo = texto.trim();
  const link = limpo.match(LINK)?.[0];
  if (!link) return CHAVE.test(limpo) ? limpo : null;

  const chave = link.split('#')[1] ?? link.match(/[?&]c=([A-Za-z0-9_-]+)/)?.[1] ?? '';
  return CHAVE.test(chave) ? chave : null;
}
