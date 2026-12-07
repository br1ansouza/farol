import { Capacitor, type PluginListenerHandle, registerPlugin } from '@capacitor/core';

import { acompanhar } from './servidor';

export interface EstadoDoAcesso {
  membro: boolean;
  servidor: string | null;
  nomeSugerido: string;
  convite: string | null;
}

interface Entrada {
  chave: string | null;
  nomeDoGrupo: string;
}

interface FarolAcessoPlugin {
  estado(): Promise<EstadoDoAcesso>;
  criarGrupo(opcoes: {
    urlDoServidor: string;
    segredo: string;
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
  addListener(
    evento: 'conviteAberto',
    aoReceber: (dados: { link: string }) => void,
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

export function montarConvite(chave: string): string {
  // A chave vai no fragmento: não aparece em log de quem processar o endereço.
  return `farol://entrar#${chave}`;
}

/**
 * Tira a chave do grupo de um convite colado ou aberto por link. Aceita a chave
 * sozinha ou dentro de uma mensagem. O conteúdo é dado não confiável: o endereço
 * do servidor nunca vem do convite.
 */
export function lerConvite(texto: string): string | null {
  const limpo = texto.trim();
  const chave = limpo.includes('farol://entrar')
    ? ((limpo.slice(limpo.indexOf('farol://entrar')).split(/\s/)[0] ?? '').split('#')[1] ?? '')
    : limpo;
  return /^[A-Za-z0-9_-]{43}$/.test(chave) ? chave : null;
}
