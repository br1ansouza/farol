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

export interface Convite {
  servidor: string;
  chave: string;
}

export function montarConvite({ servidor, chave }: Convite): string {
  // A chave vai no fragmento: não aparece em log de quem processar o endereço.
  return `farol://entrar?servidor=${encodeURIComponent(servidor)}#${chave}`;
}

/** Lê um convite colado ou aberto por link. O conteúdo é dado não confiável. */
export function lerConvite(texto: string): Partial<Convite> {
  const limpo = texto.trim();
  const inicio = limpo.indexOf('farol://entrar');
  if (inicio === -1) return /^[A-Za-z0-9_-]{43}$/.test(limpo) ? { chave: limpo } : {};

  const link = limpo.slice(inicio).split(/\s/)[0] ?? '';
  const [antes, chave = ''] = link.split('#');
  const servidor = new URLSearchParams(antes?.split('?')[1] ?? '').get('servidor') ?? '';

  return {
    chave: /^[A-Za-z0-9_-]{43}$/.test(chave) ? chave : undefined,
    servidor: servidorValido(servidor) ? servidor : undefined,
  };
}

/**
 * Só esquema, host e porta. Usuário embutido (`https://nome-conhecido@outro.host`),
 * caminho, consulta e fragmento são recusados: serviriam para disfarçar o destino.
 */
export function servidorValido(texto: string): boolean {
  let endereco: URL;
  try {
    endereco = new URL(texto);
  } catch {
    return false;
  }
  return (
    (endereco.protocol === 'https:' || endereco.protocol === 'http:') &&
    endereco.username === '' &&
    endereco.password === '' &&
    endereco.pathname === '/' &&
    endereco.search === '' &&
    endereco.hash === '' &&
    !texto.endsWith('/')
  );
}

/** O host para onde este aparelho vai mandar a localização, para mostrar antes de entrar. */
export function hostDe(servidor: string): string | null {
  return servidorValido(servidor) ? new URL(servidor).host : null;
}
