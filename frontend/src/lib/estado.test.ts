import { describe, expect, test } from 'bun:test';

import { descrever, haQuanto, inicial } from './estado';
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
  ...extra,
});

describe('descrever', () => {
  test('sem posição', () => {
    expect(descrever(null, agora)).toBe('Sem posição ainda');
  });

  test('parado e andando mostram quando foi visto', () => {
    expect(descrever(estado({}), agora)).toBe('Parado · há 2 min');
    expect(descrever(estado({ estado: 'andando' }), agora)).toBe('Andando · há 2 min');
  });

  test('parado em um lugar do grupo diz o nome', () => {
    expect(descrever(estado({ lugar: 'Casa' }), agora)).toBe('Parado em Casa · há 2 min');
  });

  test('em veículo mostra a velocidade em km/h', () => {
    expect(descrever(estado({ estado: 'em_veiculo', velocidade_ms: 17.2 }), agora)).toBe(
      'Em movimento, 62 km/h · há 2 min',
    );
    expect(descrever(estado({ estado: 'em_veiculo' }), agora)).toBe('Em movimento · há 2 min');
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
