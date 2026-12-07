import { api } from './acesso';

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

// Último estado conhecido (nomes e última posição de cada aparelho), para o app
// abrir mostrando algo na hora. Fica no armazenamento privado da WebView e é
// apagado ao sair do grupo. Credencial nenhuma passa por aqui.
export function grupoEmCache(): Grupo | null {
  try {
    const texto = localStorage.getItem(CACHE);
    return texto ? (JSON.parse(texto) as Grupo) : null;
  } catch {
    return null;
  }
}

export function limparCache() {
  localStorage.removeItem(CACHE);
}

export function guardar(grupo: Grupo): Grupo {
  localStorage.setItem(CACHE, JSON.stringify(grupo));
  return grupo;
}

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
  (await api<{ lugares: Lugar[] }>('GET', '/api/lugares')).lugares;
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
  velocidade_maxima_ms: number;
}

export const buscarPercursos = async () =>
  (await api<{ percursos: Percurso[] }>('GET', '/api/percursos')).percursos;
export const buscarTracado = async (id: string) =>
  (await api<{ pontos: [number, number][] }>('GET', `/api/percursos/${id}/tracado`)).pontos;
export type PercursoDoDia = Omit<Percurso, 'aparelho' | 'aparelho_id'>;

export const buscarHistorico = (aparelhoId: string, de: Date, ate: Date) =>
  api<{ pontos: [number, number][]; percursos: PercursoDoDia[]; dias: number }>(
    'GET',
    `/api/aparelhos/${aparelhoId}/historico?de=${encodeURIComponent(de.toISOString())}&ate=${encodeURIComponent(ate.toISOString())}`,
  );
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
/** Busca os recados pendentes. Cada um é entregue uma vez só. */
export const buscarRecados = async () =>
  (await api<{ mensagens: Recado[] }>('GET', '/api/mensagens/pendentes')).mensagens;
export const buscarEventos = async () =>
  (await api<{ eventos: Evento[] }>('GET', '/api/eventos')).eventos;
