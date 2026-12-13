import type { PercursoDoDia } from './grupo';

/**
 * O dia de um aparelho como uma linha do tempo: onde ele parou e as viagens
 * entre uma parada e outra. As paradas saem das pontas das viagens; o servidor
 * só entrega as viagens.
 */

export interface Parada {
  tipo: 'parada';
  chave: string;
  /** Lugar do grupo, quando a parada foi em um. */
  lugar: string | null;
  /** Nulo na primeira linha do dia: o aparelho já estava lá. */
  chegou_em: string | null;
  /** Nulo na última: ele ainda não saiu, ou o dia acabou. */
  saiu_em: string | null;
  /** Onde fica no mapa. */
  ponto: [number, number] | null;
}

export interface Viagem {
  tipo: 'viagem';
  chave: string;
  percurso: PercursoDoDia;
}

/** O aparelho sumiu de um lugar e reapareceu em outro: a coleta falhou no caminho. */
export interface Lacuna {
  tipo: 'lacuna';
  chave: string;
  de: string;
  ate: string;
}

export type Item = Parada | Viagem | Lacuna;

// Chegar em um ponto e sair de outro a mais que isto é um trecho sem registro.
const SALTO_M = 400;

function metros([lon1, lat1]: [number, number], [lon2, lat2]: [number, number]): number {
  const graus = Math.PI / 180;
  const dLat = (lat2 - lat1) * graus;
  const dLon = (lon2 - lon1) * graus;
  const h =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(lat1 * graus) * Math.cos(lat2 * graus) * Math.sin(dLon / 2) ** 2;
  return 2 * 6_371_008.8 * Math.asin(Math.sqrt(Math.min(h, 1)));
}

const primeiro = (percurso: PercursoDoDia) => percurso.pontos[0] ?? null;
const ultimo = (percurso: PercursoDoDia) => percurso.pontos[percurso.pontos.length - 1] ?? null;

export function emOrdem(percursos: PercursoDoDia[]): PercursoDoDia[] {
  return [...percursos].sort((a, b) => a.inicio_em.localeCompare(b.inicio_em));
}

export function montarLinhaDoTempo(percursos: PercursoDoDia[]): Item[] {
  const viagens = emOrdem(percursos);
  const [primeira] = viagens;
  if (!primeira) return [];

  const itens: Item[] = [
    {
      tipo: 'parada',
      chave: `saida-${primeira.id}`,
      lugar: primeira.origem,
      chegou_em: null,
      saiu_em: primeira.inicio_em,
      ponto: primeiro(primeira),
    },
  ];

  viagens.forEach((percurso, indice) => {
    itens.push({ tipo: 'viagem', chave: percurso.id, percurso });
    // A caminho: ainda não há chegada para mostrar.
    if (percurso.fim_em === null) return;

    const seguinte = viagens[indice + 1];
    const chegada = ultimo(percurso);
    const saida = seguinte ? primeiro(seguinte) : null;

    if (seguinte && chegada && saida && metros(chegada, saida) > SALTO_M) {
      itens.push(
        {
          tipo: 'parada',
          chave: `chegada-${percurso.id}`,
          lugar: percurso.destino,
          chegou_em: percurso.fim_em,
          saiu_em: null,
          ponto: chegada,
        },
        {
          tipo: 'lacuna',
          chave: `lacuna-${percurso.id}`,
          de: percurso.fim_em,
          ate: seguinte.inicio_em,
        },
        {
          tipo: 'parada',
          chave: `saida-${seguinte.id}`,
          lugar: seguinte.origem,
          chegou_em: null,
          saiu_em: seguinte.inicio_em,
          ponto: saida,
        },
      );
      return;
    }

    itens.push({
      tipo: 'parada',
      chave: `chegada-${percurso.id}`,
      lugar: percurso.destino ?? seguinte?.origem ?? null,
      chegou_em: percurso.fim_em,
      saiu_em: seguinte?.inicio_em ?? null,
      ponto: chegada,
    });
  });

  return itens;
}

export interface ResumoDoDia {
  viagens: number;
  distancia_m: number;
  /** Tempo a caminho, somando as viagens. */
  em_viagem_s: number;
}

export function resumirDia(percursos: PercursoDoDia[]): ResumoDoDia {
  return percursos.reduce<ResumoDoDia>(
    (soma, percurso) => ({
      viagens: soma.viagens + 1,
      distancia_m: soma.distancia_m + percurso.distancia_m,
      em_viagem_s: soma.em_viagem_s + percurso.duracao_s,
    }),
    { viagens: 0, distancia_m: 0, em_viagem_s: 0 },
  );
}

/** Quanto tempo o aparelho ficou na parada; nulo quando não se sabe uma das pontas. */
export function tempoNaParada(parada: Parada, agora: number | null = null): number | null {
  if (!parada.chegou_em) return null;
  const fim = parada.saiu_em ? new Date(parada.saiu_em).getTime() : agora;
  if (fim === null) return null;
  return Math.max(0, Math.round((fim - new Date(parada.chegou_em).getTime()) / 1000));
}
