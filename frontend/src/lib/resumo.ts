import type { Aparelho, Percurso } from './grupo';

/**
 * A semana do grupo em números: quanto cada um rodou, em que dias, e para onde.
 * Sai dos percursos concluídos dos últimos sete dias, contando hoje.
 */

export const DIAS = 7;

export interface DiaDaSemana {
  /** Começo do dia, na hora local. */
  inicio: Date;
  metros: number;
  viagens: number;
}

export interface PessoaNaSemana {
  aparelho_id: string;
  nome: string;
  foto_hash: string | null;
  este: boolean;
  metros: number;
  /** Tempo a caminho. */
  segundos: number;
  viagens: number;
  /** Quanto da distância foi a pé. */
  a_pe_m: number;
  maxima_ms: number | null;
}

export interface ResumoDaSemana {
  /** Sete dias, do mais antigo para hoje. */
  dias: DiaDaSemana[];
  metros: number;
  segundos: number;
  viagens: number;
  a_pe_m: number;
  /** Quem rodou mais vem primeiro; quem não saiu do lugar fica no fim, com zero. */
  pessoas: PessoaNaSemana[];
  /** Os lugares do grupo aonde mais se chegou. */
  destinos: { lugar: string; vezes: number }[];
  /** A viagem mais longa da semana. */
  maior: Percurso | null;
}

function inicioDoDia(data: Date): Date {
  const dia = new Date(data);
  dia.setHours(0, 0, 0, 0);
  return dia;
}

/** Do começo do dia, seis dias atrás, até o começo de amanhã. */
export function periodoDaSemana(agora: Date = new Date()): { de: Date; ate: Date } {
  const de = inicioDoDia(agora);
  de.setDate(de.getDate() - (DIAS - 1));
  const ate = inicioDoDia(agora);
  ate.setDate(ate.getDate() + 1);
  return { de, ate };
}

export function resumirSemana(
  percursos: Percurso[],
  aparelhos: Aparelho[],
  agora: Date = new Date(),
): ResumoDaSemana {
  const { de } = periodoDaSemana(agora);
  const dias: DiaDaSemana[] = Array.from({ length: DIAS }, (_, indice) => {
    const inicio = new Date(de);
    inicio.setDate(de.getDate() + indice);
    return { inicio, metros: 0, viagens: 0 };
  });

  const pessoas = new Map<string, PessoaNaSemana>(
    aparelhos.map(({ id, nome, foto_hash, este }) => [
      id,
      {
        aparelho_id: id,
        nome,
        foto_hash,
        este,
        metros: 0,
        segundos: 0,
        viagens: 0,
        a_pe_m: 0,
        maxima_ms: null,
      },
    ]),
  );
  const chegadas = new Map<string, number>();
  let maior: Percurso | null = null;

  for (const percurso of percursos) {
    const dia = dias.find(
      ({ inicio }) => inicio.getTime() === inicioDoDia(new Date(percurso.inicio_em)).getTime(),
    );
    // Fora da semana, ou de quem já saiu do grupo: não entra na conta.
    const pessoa = pessoas.get(percurso.aparelho_id);
    if (!dia || !pessoa) continue;

    dia.metros += percurso.distancia_m;
    dia.viagens += 1;
    pessoa.metros += percurso.distancia_m;
    pessoa.segundos += percurso.duracao_s;
    pessoa.viagens += 1;
    if (percurso.modo === 'a_pe') pessoa.a_pe_m += percurso.distancia_m;
    if (percurso.velocidade_maxima_ms !== null) {
      pessoa.maxima_ms = Math.max(pessoa.maxima_ms ?? 0, percurso.velocidade_maxima_ms);
    }
    if (percurso.destino) chegadas.set(percurso.destino, (chegadas.get(percurso.destino) ?? 0) + 1);
    if (!maior || percurso.distancia_m > maior.distancia_m) maior = percurso;
  }

  const lista = [...pessoas.values()].sort((a, b) => b.metros - a.metros);
  const soma = (campo: 'metros' | 'segundos' | 'viagens' | 'a_pe_m') =>
    lista.reduce((total, pessoa) => total + pessoa[campo], 0);

  return {
    dias,
    metros: soma('metros'),
    segundos: soma('segundos'),
    viagens: soma('viagens'),
    a_pe_m: soma('a_pe_m'),
    pessoas: lista,
    destinos: [...chegadas]
      .map(([lugar, vezes]) => ({ lugar, vezes }))
      .sort((a, b) => b.vezes - a.vezes || a.lugar.localeCompare(b.lugar))
      .slice(0, 4),
    maior,
  };
}
