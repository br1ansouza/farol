import { api } from './acesso';
import { criarMemoria } from './memoria';

export type EstadoDeMovimento = 'parado' | 'andando' | 'em_veiculo';

export interface EstadoDoAparelho {
  lat: number;
  lon: number;
  precisao_m: number;
  velocidade_ms: number | null;
  estado: EstadoDeMovimento;
  bateria: number | null;
  visto_em: string;
  desde: string;
  lugar: string | null;
}

export interface Lugar {
  id: string;
  nome: string;
  lat: number;
  lon: number;
  raio_m: number;
}

export interface Aparelho {
  id: string;
  nome: string;
  foto_hash: string | null;
  /** Pausou o compartilhamento por conta própria. */
  pausado: boolean;
  estado: EstadoDoAparelho | null;
  entrou_em: string;
  este: boolean;
}

export interface Grupo {
  nome: string;
  trancado: boolean;
  aceita_novos: boolean;
  tranca_sozinho_em: string;
  aparelhos: Aparelho[];
}

export interface Evento {
  id: string;
  tipo: string;
  aparelho: string | null;
  em: string;
}

const CACHE = 'farol:grupo';
const CACHE_DE_LUGARES = 'farol:lugares';
const CACHE_DE_PERCURSOS = 'farol:percursos';

// Último estado conhecido (nomes e última posição de cada aparelho, lugares e o
// resumo dos percursos), para o app abrir mostrando algo na hora, sem esperar o
// servidor. Fica no armazenamento privado da WebView e é apagado ao sair do
// grupo. Credencial nenhuma passa por aqui.
function ler<T>(chave: string): T | null {
  try {
    const texto = localStorage.getItem(chave);
    return texto ? (JSON.parse(texto) as T) : null;
  } catch {
    return null;
  }
}

function gravar<T>(chave: string, valor: T): T {
  try {
    localStorage.setItem(chave, JSON.stringify(valor));
  } catch {
    // Sem espaço ou sem armazenamento: o app só abre sem o que estava guardado.
  }
  return valor;
}

export const grupoEmCache = () => ler<Grupo>(CACHE);
export const lugaresEmCache = () => ler<Lugar[]>(CACHE_DE_LUGARES) ?? [];
export const percursosEmCache = () => ler<Percurso[]>(CACHE_DE_PERCURSOS) ?? [];

// Só em memória, até o app fechar. O traçado de um percurso concluído não muda
// mais. O histórico de um dia que já acabou quase não muda: só se um aparelho
// que estava sem rede enviar depois o que tinha na fila, e por isso vence logo.
const tracados = criarMemoria<[number, number][]>(30);
const historicos = criarMemoria<Historico>(20, 10 * 60_000);

export function limparCache() {
  for (const chave of [CACHE, CACHE_DE_LUGARES, CACHE_DE_PERCURSOS]) localStorage.removeItem(chave);
  tracados.limpar();
  historicos.limpar();
  periodos.limpar();
}

export const guardar = (grupo: Grupo) => gravar(CACHE, grupo);

export const buscarGrupo = async () => guardar(await api<Grupo>('GET', '/api/grupo'));
export const trancar = async () => guardar(await api<Grupo>('POST', '/api/grupo/trancar'));
export const destrancar = async () => guardar(await api<Grupo>('POST', '/api/grupo/destrancar'));
export const trocarChave = async () =>
  (await api<{ chave: string }>('POST', '/api/grupo/chave')).chave;
export const removerAparelho = (id: string) => api<void>('DELETE', `/api/aparelhos/${id}`);
export const renomear = (nome: string) => api<{ nome: string }>('PUT', '/api/perfil', { nome });
export const enviarFoto = (foto: string) =>
  api<{ foto_hash: string }>('PUT', '/api/perfil/foto', { foto });
export const informarCompartilhamento = (ativo: boolean) =>
  api<{ pausado: boolean }>('PUT', '/api/perfil/compartilhamento', { ativo });
export const removerFoto = () => api<void>('DELETE', '/api/perfil/foto');
export const buscarLugares = async () =>
  gravar(CACHE_DE_LUGARES, (await api<{ lugares: Lugar[] }>('GET', '/api/lugares')).lugares);
export const criarLugar = (lugar: Omit<Lugar, 'id'>) => api<Lugar>('POST', '/api/lugares', lugar);
export const atualizarLugar = (id: string, lugar: Omit<Lugar, 'id'>) =>
  api<Lugar>('PUT', `/api/lugares/${id}`, lugar);
export const removerLugar = (id: string) => api<void>('DELETE', `/api/lugares/${id}`);
export interface Percurso {
  id: string;
  aparelho_id: string;
  aparelho: string;
  inicio_em: string;
  fim_em: string;
  origem: string | null;
  destino: string | null;
  duracao_s: number;
  distancia_m: number;
  velocidade_media_ms: number;
  /** A pé a leitura vem da rede, sem velocidade: não há máxima. */
  velocidade_maxima_ms: number | null;
  modo: 'veiculo' | 'a_pe';
  parado_s: number;
}

export const buscarPercursos = async () =>
  gravar(
    CACHE_DE_PERCURSOS,
    (await api<{ percursos: Percurso[] }>('GET', '/api/percursos')).percursos,
  );

const periodos = criarMemoria<Percurso[]>(4, 5 * 60_000);

/** Todos os percursos concluídos do grupo que começaram no período: o que o resumo da semana soma. */
export async function buscarPercursosDoPeriodo(de: Date, ate: Date): Promise<Percurso[]> {
  const chave = `${de.toISOString()}|${ate.toISOString()}`;
  const guardado = periodos.ler(chave);
  if (guardado) return guardado;

  const { percursos } = await api<{ percursos: Percurso[] }>(
    'GET',
    `/api/percursos?de=${encodeURIComponent(de.toISOString())}&ate=${encodeURIComponent(ate.toISOString())}`,
  );
  return periodos.gravar(chave, percursos);
}

export async function buscarTracado(id: string): Promise<[number, number][]> {
  const guardado = tracados.ler(id);
  if (guardado) return guardado;

  const { pontos } = await api<{ pontos: [number, number][] }>(
    'GET',
    `/api/percursos/${id}/tracado`,
  );
  return tracados.gravar(id, pontos);
}

/** Um percurso no histórico de um dia: leva o próprio traçado e pode estar em andamento. */
export interface PercursoDoDia extends Omit<Percurso, 'aparelho' | 'aparelho_id' | 'fim_em'> {
  /** Nulo enquanto o aparelho ainda está a caminho. */
  fim_em: string | null;
  em_andamento: boolean;
  /** O traçado, como lista de [lon, lat]. */
  pontos: [number, number][];
}

export interface Historico {
  pontos: [number, number][];
  percursos: PercursoDoDia[];
  dias: number;
}

/**
 * O histórico de um aparelho em um dia. Dia que já acabou é reaproveitado. O de
 * hoje ainda está acontecendo: `marca` diz o que quem chama sabe dele (a última
 * posição do aparelho, um pedido de busca), e só a mesma marca reaproveita a resposta.
 */
export async function buscarHistorico(
  aparelhoId: string,
  de: Date,
  ate: Date,
  marca = '',
): Promise<Historico> {
  const fechado = ate.getTime() <= Date.now();
  const chave = `${aparelhoId}|${de.toISOString()}|${ate.toISOString()}|${fechado ? '' : marca}`;
  const guardado = historicos.ler(chave);
  if (guardado) return guardado;

  const historico = await api<Historico>(
    'GET',
    `/api/aparelhos/${aparelhoId}/historico?de=${encodeURIComponent(de.toISOString())}&ate=${encodeURIComponent(ate.toISOString())}`,
  );
  return historicos.gravar(chave, historico);
}
export interface Recado {
  id: string;
  de_id: string;
  de: string | null;
  texto: string;
  /** Aviso gerado pelo servidor ("não sai de Casa há 7 dias"): não tem resposta. */
  automatica: boolean;
  em: string;
}

export const enviarRecado = (para: string, texto: string) =>
  api<void>('POST', '/api/mensagens', { para, texto });
export const buscarEventos = async () =>
  (await api<{ eventos: Evento[] }>('GET', '/api/eventos')).eventos;
