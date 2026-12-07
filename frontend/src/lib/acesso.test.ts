import { expect, test } from 'bun:test';

import { lerConvite, montarConvite } from './acesso';

const chave = 'a'.repeat(43);

test('monta o convite e lê a chave de volta', () => {
  expect(montarConvite(chave)).toBe(`farol://entrar#${chave}`);
  expect(lerConvite(montarConvite(chave))).toBe(chave);
});

test('aceita a chave sozinha e o link no meio de uma mensagem', () => {
  expect(lerConvite(` ${chave} `)).toBe(chave);
  expect(lerConvite(`entra aí: farol://entrar#${chave} valeu`)).toBe(chave);
});

test('convite antigo com servidor embutido: lê a chave e ignora o servidor', () => {
  expect(lerConvite(`farol://entrar?servidor=https%3A%2F%2Fevil.example#${chave}`)).toBe(chave);
});

test('ignora chave mal formada e texto qualquer', () => {
  expect(lerConvite('farol://entrar#curta')).toBeNull();
  expect(lerConvite('oi tudo bem')).toBeNull();
});
