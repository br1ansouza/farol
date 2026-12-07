import { beforeEach, expect, test } from 'bun:test';

import { paraTeste, reiniciar } from './servidor';

beforeEach(reiniciar);

test('falha recente é servidor acordando; falha que dura vira indisponível', () => {
  const inicio = 1_000_000;

  paraTeste.falha(inicio);
  expect(paraTeste.estadoAtual()).toBe('acordando');

  paraTeste.falha(inicio + 60_000);
  expect(paraTeste.estadoAtual()).toBe('acordando');

  paraTeste.falha(inicio + 120_000);
  expect(paraTeste.estadoAtual()).toBe('indisponivel');
});

test('uma resposta boa volta ao normal e zera a contagem', () => {
  paraTeste.falha(1_000_000);
  paraTeste.sucesso();
  expect(paraTeste.estadoAtual()).toBe('pronto');

  paraTeste.falha(9_000_000);
  expect(paraTeste.estadoAtual()).toBe('acordando');
});
