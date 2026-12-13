import { describe, expect, test } from 'bun:test';

import type { PercursoDoDia } from './grupo';
import { montarLinhaDoTempo, resumirDia, tempoNaParada } from './historico';

// Pontos inventados no meio do Atlântico; 0,01 grau de latitude dá ~1,1 km.
const percurso = (extra: Partial<PercursoDoDia>): PercursoDoDia => ({
  id: 'a',
  inicio_em: '2026-12-07T12:00:00Z',
  fim_em: '2026-12-07T12:20:00Z',
  origem: 'Casa',
  destino: 'Trabalho',
  duracao_s: 1200,
  distancia_m: 9000,
  velocidade_media_ms: 7.5,
  velocidade_maxima_ms: 15,
  modo: 'veiculo',
  parado_s: 60,
  em_andamento: false,
  pontos: [
    [-20.25, -30.5],
    [-20.25, -30.42],
  ],
  ...extra,
});

const ida = percurso({});
const volta = percurso({
  id: 'b',
  inicio_em: '2026-12-07T18:00:00Z',
  fim_em: '2026-12-07T18:25:00Z',
  origem: 'Trabalho',
  destino: 'Casa',
  pontos: [
    [-20.25, -30.42],
    [-20.25, -30.5],
  ],
});

describe('linha do tempo do dia', () => {
  test('sem viagem não há linha', () => {
    expect(montarLinhaDoTempo([])).toEqual([]);
  });

  test('ida e volta: parada, viagem, parada, viagem, parada, em ordem de horário', () => {
    const itens = montarLinhaDoTempo([volta, ida]);

    expect(itens.map((item) => item.tipo)).toEqual([
      'parada',
      'viagem',
      'parada',
      'viagem',
      'parada',
    ]);

    const [saida, , noTrabalho, , emCasa] = itens;
    expect(saida).toMatchObject({ lugar: 'Casa', chegou_em: null, saiu_em: ida.inicio_em });
    expect(noTrabalho).toMatchObject({
      lugar: 'Trabalho',
      chegou_em: ida.fim_em,
      saiu_em: volta.inicio_em,
    });
    expect(emCasa).toMatchObject({ lugar: 'Casa', chegou_em: volta.fim_em, saiu_em: null });
  });

  test('parada fora de lugar do grupo usa o nome que a viagem seguinte souber', () => {
    const semDestino = percurso({ destino: null });
    const [, , parada] = montarLinhaDoTempo([semDestino, volta]);

    expect(parada).toMatchObject({ lugar: 'Trabalho' });
  });

  test('viagem em andamento fecha a linha: ainda não há chegada', () => {
    const aCaminho = percurso({ id: 'c', fim_em: null, em_andamento: true, destino: null });
    const itens = montarLinhaDoTempo([aCaminho]);

    expect(itens.map((item) => item.tipo)).toEqual(['parada', 'viagem']);
  });

  test('chegar em um ponto e sair de outro, longe, mostra o trecho sem registro', () => {
    const deOutroLugar = percurso({
      id: 'd',
      inicio_em: '2026-12-07T18:00:00Z',
      fim_em: '2026-12-07T18:25:00Z',
      origem: null,
      destino: 'Casa',
      pontos: [
        [-20.25, -30.3],
        [-20.25, -30.5],
      ],
    });
    const itens = montarLinhaDoTempo([ida, deOutroLugar]);

    expect(itens.map((item) => item.tipo)).toEqual([
      'parada',
      'viagem',
      'parada',
      'lacuna',
      'parada',
      'viagem',
      'parada',
    ]);
    expect(itens[2]).toMatchObject({ lugar: 'Trabalho', saiu_em: null });
    expect(itens[3]).toMatchObject({ de: ida.fim_em, ate: deOutroLugar.inicio_em });
    expect(itens[4]).toMatchObject({ lugar: null, chegou_em: null });
  });
});

describe('resumo do dia', () => {
  test('soma viagens, distância e tempo a caminho', () => {
    expect(resumirDia([ida, volta])).toEqual({
      viagens: 2,
      distancia_m: 18000,
      em_viagem_s: 2400,
    });
  });
});

describe('tempo na parada', () => {
  const [, , noTrabalho, , emCasa] = montarLinhaDoTempo([ida, volta]);

  test('da chegada até a saída', () => {
    if (noTrabalho?.tipo !== 'parada') throw new Error('esperava uma parada');
    expect(tempoNaParada(noTrabalho)).toBe(5 * 3600 + 40 * 60);
  });

  test('sem saída, conta até agora; sem agora, não se sabe', () => {
    if (emCasa?.tipo !== 'parada') throw new Error('esperava uma parada');
    expect(tempoNaParada(emCasa)).toBeNull();
    expect(tempoNaParada(emCasa, new Date('2026-12-07T19:25:00Z').getTime())).toBe(3600);
  });
});
