import { describe, expect, test } from 'bun:test';

import { hostDe, lerConvite, montarConvite, servidorValido } from './acesso';

const chave = 'a'.repeat(43);

describe('convite', () => {
  test('monta e lê de volta', () => {
    const link = montarConvite({ servidor: 'https://farol.exemplo.com', chave });

    expect(lerConvite(link)).toEqual({ servidor: 'https://farol.exemplo.com', chave });
  });

  test('aceita a chave sozinha e o link no meio de uma mensagem', () => {
    expect(lerConvite(` ${chave} `)).toEqual({ chave });
    expect(
      lerConvite(
        `entra aí: farol://entrar?servidor=https%3A%2F%2Ffarol.exemplo.com#${chave} valeu`,
      ),
    ).toEqual({
      servidor: 'https://farol.exemplo.com',
      chave,
    });
  });

  test('ignora chave mal formada e texto qualquer', () => {
    expect(
      lerConvite('farol://entrar?servidor=https%3A%2F%2Ffarol.exemplo.com#curta').chave,
    ).toBeUndefined();
    expect(lerConvite('oi tudo bem')).toEqual({});
  });

  test('não aceita servidor disfarçado com usuário embutido, caminho ou outro esquema', () => {
    const com = (servidor: string) =>
      lerConvite(`farol://entrar?servidor=${encodeURIComponent(servidor)}#${chave}`).servidor;

    expect(com('https://farol.familia.com@evil.example')).toBeUndefined();
    expect(com('https://evil.example/farol.familia.com')).toBeUndefined();
    expect(com('https://evil.example?x=1')).toBeUndefined();
    expect(com('javascript:alert(1)')).toBeUndefined();
    expect(com('https://farol.exemplo.com:8443')).toBe('https://farol.exemplo.com:8443');
  });
});

test('servidorValido e hostDe', () => {
  expect(servidorValido('https://farol.exemplo.com')).toBe(true);
  expect(servidorValido('http://127.0.0.1:4000')).toBe(true);
  expect(servidorValido('https://farol.exemplo.com/')).toBe(false);
  expect(servidorValido('farol.exemplo.com')).toBe(false);
  expect(hostDe('https://farol.exemplo.com:8443')).toBe('farol.exemplo.com:8443');
  expect(hostDe('https://a@b.example')).toBeNull();
});
