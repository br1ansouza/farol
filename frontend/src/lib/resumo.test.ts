import { describe, expect, test } from 'bun:test';

import type { Aparelho, Percurso } from './grupo';
import { periodoDaSemana, resumirSemana } from './resumo';

// Sábado, 12 de dezembro de 2026, à noite, na hora local de quem roda o teste.
const agora = new Date(2026, 11, 12, 20, 0, 0);

const aparelho = (id: string, nome: string, este = false): Aparelho => ({
  id,
  nome,
  foto_hash: null,
  pausado: false,
  estado: null,
  entrou_em: '2026-12-01T00:00:00Z',
  este,
});

const percurso = (extra: Partial<Percurso>): Percurso => ({
  id: 'p',
  aparelho_id: 'lia',
  aparelho: 'Lia',
  inicio_em: new Date(2026, 11, 12, 9, 0).toISOString(),
  fim_em: new Date(2026, 11, 12, 9, 20).toISOString(),
  origem: 'Casa',
  destino: 'Trabalho',
  duracao_s: 1200,
  distancia_m: 9000,
  velocidade_media_ms: 7.5,
  velocidade_maxima_ms: 15,
  modo: 'veiculo',
  parado_s: 0,
  ...extra,
});

const grupo = [aparelho('rafa', 'Rafa', true), aparelho('lia', 'Lia'), aparelho('caio', 'Caio')];

describe('resumo da semana', () => {
  test('o período são sete dias, contando hoje', () => {
    const { de, ate } = periodoDaSemana(agora);

    expect(de).toEqual(new Date(2026, 11, 6, 0, 0, 0));
    expect(ate).toEqual(new Date(2026, 11, 13, 0, 0, 0));
  });

  test('soma por pessoa e por dia, com quem rodou mais na frente', () => {
    const resumo = resumirSemana(
      [
        percurso({ id: 'a' }),
        percurso({
          id: 'b',
          inicio_em: new Date(2026, 11, 10, 18, 0).toISOString(),
          distancia_m: 3000,
          duracao_s: 2400,
          modo: 'a_pe',
          velocidade_maxima_ms: null,
          destino: 'Parque',
        }),
        percurso({
          id: 'c',
          aparelho_id: 'rafa',
          aparelho: 'Rafa',
          distancia_m: 20000,
          velocidade_maxima_ms: 25,
        }),
      ],
      grupo,
      agora,
    );

    expect(resumo.metros).toBe(32000);
    expect(resumo.viagens).toBe(3);
    expect(resumo.a_pe_m).toBe(3000);
    expect(resumo.pessoas.map(({ nome, metros }) => [nome, metros])).toEqual([
      ['Rafa', 20000],
      ['Lia', 12000],
      ['Caio', 0],
    ]);
    expect(resumo.pessoas[1]).toMatchObject({ viagens: 2, segundos: 3600, a_pe_m: 3000 });
    expect(resumo.pessoas[1]?.maxima_ms).toBe(15);

    // Sete dias: quinta (10) é o quinto, sábado (12) é o último.
    expect(resumo.dias.map(({ metros }) => metros)).toEqual([0, 0, 0, 0, 3000, 0, 29000]);
    expect(resumo.maior?.id).toBe('c');
    expect(resumo.destinos).toEqual([
      { lugar: 'Trabalho', vezes: 2 },
      { lugar: 'Parque', vezes: 1 },
    ]);
  });

  test('percurso de fora da semana ou de quem saiu do grupo não entra', () => {
    const resumo = resumirSemana(
      [
        percurso({ id: 'velho', inicio_em: new Date(2026, 11, 3, 9, 0).toISOString() }),
        percurso({ id: 'de-fora', aparelho_id: 'saiu' }),
      ],
      grupo,
      agora,
    );

    expect(resumo.viagens).toBe(0);
    expect(resumo.maior).toBeNull();
  });
});
