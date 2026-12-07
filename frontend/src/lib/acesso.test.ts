import { expect, test } from 'bun:test';

import { lerConvite, montarConvite } from './acesso';

const chave = 'a'.repeat(43);

test('monta o convite como link do servidor e lê a chave de volta', () => {
  const convite = montarConvite(chave, 'https://farol.exemplo');
  expect(convite).toBe(`https://farol.exemplo/entrar#${chave}`);
  expect(lerConvite(convite)).toBe(chave);
  expect(lerConvite(`entra aí: ${convite} valeu`)).toBe(chave);
});

test('lê o convite no formato antigo e o que a página do convite repassa ao app', () => {
  expect(lerConvite(`farol://entrar#${chave}`)).toBe(chave);
  expect(lerConvite(`farol://entrar?c=${chave}`)).toBe(chave);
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
  expect(lerConvite('https://farol.exemplo/entrar#curta')).toBeNull();
  expect(lerConvite(`https://farol.exemplo/outra#${chave}`)).toBeNull();
  expect(lerConvite('oi tudo bem')).toBeNull();
});
