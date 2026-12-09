import { describe, expect, test } from 'bun:test';

import {
  descrever,
  destaque,
  distancia,
  duracao,
  haQuanto,
  inicial,
  quandoFoi,
  resumo,
  semSinal,
  situacao,
  trajeto,
} from './estado';
import type { EstadoDoAparelho } from './grupo';

const agora = new Date('2026-12-07T15:00:00Z').getTime();

const estado = (extra: Partial<EstadoDoAparelho>): EstadoDoAparelho => ({
  lugar: null,
  lat: -30.5,
  lon: -20.25,
  precisao_m: 10,
  velocidade_ms: null,
  estado: 'parado',
  bateria: 80,
  visto_em: '2026-12-07T14:58:00Z',
  desde: '2026-12-07T14:58:00Z',
  ...extra,
});

describe('situação do aparelho', () => {
  test('sem posição', () => {
    expect(situacao(null, agora).titulo).toBe('Sem posição ainda');
    expect(descrever(null, agora)).toBe('Sem posição ainda');
  });

  test('em veículo: a velocidade é o que importa', () => {
    const emVeiculo = estado({
      estado: 'em_veiculo',
      velocidade_ms: 17.2,
      desde: '2026-12-07T14:40:00Z',
    });

    expect(situacao(emVeiculo, agora)).toEqual({
      titulo: '62 km/h',
      detalhe: 'Em movimento há 20 min',
    });
    expect(descrever(emVeiculo, agora)).toBe('62 km/h · em movimento');
    expect(situacao(estado({ estado: 'em_veiculo' }), agora).titulo).toBe('Em movimento');
  });

  test('parado: onde está e há quanto tempo', () => {
    const emCasa = estado({ lugar: 'Casa', desde: '2026-12-07T12:50:00Z' });

    expect(situacao(emCasa, agora)).toEqual({ titulo: 'Em Casa', detalhe: 'há 2 h 10 min' });
    expect(descrever(emCasa, agora)).toBe('Em Casa há 2 h 10 min');
    expect(descrever(estado({ desde: '2026-12-07T14:25:00Z' }), agora)).toBe('Parado há 35 min');
  });

  test('quem pausou aparece como pausado, não como parado no último lugar', () => {
    const emCasa = estado({ lugar: 'Casa', visto_em: '2026-12-07T14:20:00Z' });

    expect(situacao(emCasa, agora, true)).toEqual({
      titulo: 'Pausado',
      detalhe: 'Última posição há 40 min',
    });
    expect(descrever(emCasa, agora, true)).toBe('Pausado · última posição há 40 min');
  });

  test('andando', () => {
    expect(descrever(estado({ estado: 'andando', desde: '2026-12-07T14:55:00Z' }), agora)).toBe(
      'Andando há 5 min',
    );
  });
});

test('resumo do percurso', () => {
  const percurso = {
    duracao_s: 23 * 60,
    distancia_m: 18_400,
    velocidade_media_ms: 13.33,
    velocidade_maxima_ms: 25.55,
  };
  expect(resumo(percurso)).toBe('23 min · 18,4 km · média 48 km/h · máxima 92 km/h');

  const comParada = { ...percurso, modo: 'veiculo' as const, parado_s: 190 };
  expect(resumo(comParada)).toBe(
    '23 min · 18,4 km · média 48 km/h · máxima 92 km/h · parado 3 min',
  );

  const caminhada = {
    duracao_s: 1500,
    distancia_m: 1600,
    velocidade_media_ms: 1.07,
    velocidade_maxima_ms: null,
    modo: 'a_pe' as const,
    parado_s: 300,
  };
  expect(resumo(caminhada)).toBe('A pé · 25 min · 1,6 km · média 4 km/h · parado 5 min');
  expect(destaque(caminhada)).toEqual({ valor: '5 min', rotulo: 'Parado' });
  expect(destaque(comParada)).toEqual({ valor: '92 km/h', rotulo: 'Máxima' });
  expect(duracao(3600)).toBe('1 h');
  expect(duracao(3600 + 20 * 60)).toBe('1 h 20 min');
  expect(distancia(640)).toBe('640 m');
});

test('quandoFoi', () => {
  const meioDia = new Date(2026, 11, 7, 12, 0).getTime();

  expect(quandoFoi(new Date(2026, 11, 7, 8, 5).toISOString(), meioDia)).toBe('Hoje, 08:05');
  expect(quandoFoi(new Date(2026, 11, 6, 23, 30).toISOString(), meioDia)).toBe('Ontem, 23:30');
  expect(quandoFoi(new Date(2026, 11, 4, 19, 5).toISOString(), meioDia)).toBe('sex., 04/12, 19:05');
});

test('trajeto', () => {
  expect(trajeto('Casa', 'Trabalho')).toBe('Casa → Trabalho');
  expect(trajeto('Casa', null)).toBe('Saiu de Casa');
  expect(trajeto(null, 'Trabalho')).toBe('Chegou em Trabalho');
  expect(trajeto(null, null)).toBe('Percurso');
});

describe('sem sinal', () => {
  const emCasa = (visto_em: string) =>
    estado({ lugar: 'Casa', visto_em, desde: '2026-12-07T05:00:00Z' });

  test('com notícia recente vale o estado normal', () => {
    const recente = emCasa('2026-12-07T12:30:00Z');

    expect(semSinal(recente, agora)).toBe(false);
    expect(situacao(recente, agora).titulo).toBe('Em Casa');
  });

  test('horas sem notícia: diz quando e onde foi visto, sem afirmar onde está', () => {
    const sumido = emCasa('2026-12-07T06:00:00Z');

    expect(semSinal(sumido, agora)).toBe(true);
    expect(situacao(sumido, agora)).toEqual({
      titulo: 'Sem sinal',
      detalhe: 'Visto em Casa há 9 h',
    });
    expect(descrever(sumido, agora)).toBe('Sem sinal · visto há 9 h');
  });

  test('fora de lugar conhecido, só quando foi visto', () => {
    const sumido = estado({ visto_em: '2026-12-07T06:00:00Z' });

    expect(situacao(sumido, agora).detalhe).toBe('Visto há 9 h');
  });

  test('quem pausou continua aparecendo como pausado', () => {
    const pausado = emCasa('2026-12-07T06:00:00Z');

    expect(situacao(pausado, agora, true).titulo).toBe('Pausado');
  });

  test('sem posição nenhuma não é sem sinal', () => {
    expect(semSinal(null, agora)).toBe(false);
  });
});

test('haQuanto', () => {
  expect(haQuanto('2026-12-07T14:59:50Z', agora)).toBe('agora');
  expect(haQuanto('2026-12-07T13:00:00Z', agora)).toBe('há 2 h');
  expect(haQuanto('2026-12-06T14:00:00Z', agora)).toBe('há 1 dia');
  expect(haQuanto('2026-12-04T15:00:00Z', agora)).toBe('há 3 dias');
});

test('inicial aceita emoji composto', () => {
  expect(inicial('moto do brian')).toBe('M');
  expect(inicial(' 👨‍👩‍👧 família')).toBe('👨‍👩‍👧');
  expect(inicial('')).toBe('?');
});
