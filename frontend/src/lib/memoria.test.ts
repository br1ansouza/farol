import { expect, test } from 'bun:test';

import { criarMemoria } from './memoria';

test('devolve o que foi guardado e nada para chave desconhecida', () => {
  const memoria = criarMemoria<number[]>(3);

  memoria.gravar('a', [1, 2]);

  expect(memoria.ler('a')).toEqual([1, 2]);
  expect(memoria.ler('b')).toBeUndefined();
});

test('passou do máximo, sai o mais antigo', () => {
  const memoria = criarMemoria<string>(2);

  memoria.gravar('a', 'primeiro');
  memoria.gravar('b', 'segundo');
  memoria.gravar('a', 'primeiro de novo');
  memoria.gravar('c', 'terceiro');

  expect(memoria.ler('b')).toBeUndefined();
  expect(memoria.ler('a')).toBe('primeiro de novo');
  expect(memoria.ler('c')).toBe('terceiro');
});

test('com validade, o que venceu não volta', () => {
  const memoria = criarMemoria<string>(5, 10 * 60_000);
  const inicio = 1_000_000;

  memoria.gravar('dia', 'trajeto', inicio);

  expect(memoria.ler('dia', inicio + 9 * 60_000)).toBe('trajeto');
  expect(memoria.ler('dia', inicio + 11 * 60_000)).toBeUndefined();
});

test('limpar esvazia tudo', () => {
  const memoria = criarMemoria<string>(5);

  memoria.gravar('a', 'x');
  memoria.limpar();

  expect(memoria.ler('a')).toBeUndefined();
});
