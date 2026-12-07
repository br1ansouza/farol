# Publicar o servidor

O servidor é uma release do Phoenix em imagem Docker. Precisa de um Postgres **com PostGIS**
e de TLS na frente (o app só fala `https` e `wss` fora do build de depuração).

## Imagem

```sh
docker build -t farol backend
```

## Variáveis de ambiente

| Variável | Obrigatória | Para quê |
|---|---|---|
| `DATABASE_URL` | sim | `ecto://usuario:senha@host/banco`, em um Postgres com a extensão PostGIS disponível |
| `SECRET_KEY_BASE` | sim | Gere com `mix phx.gen.secret` |
| `PHX_HOST` | sim | Domínio público do servidor |
| `SEGREDO_DE_INSTALACAO` | sim | Mínimo de 32 caracteres. Sem ele ninguém cria grupo. Gere com `openssl rand -base64 32` |
| `PORT` | não | Padrão 4000 |
| `DATABASE_SSL` | não | `true` quando o banco exige TLS |
| `POOL_SIZE` | não | Padrão 10 |
| `HISTORICO_DIAS` | não | Dias de histórico guardados. Padrão 10, mínimo 7 |
| `PROXY_CONFIAVEL` | não | `true` só quando há um proxy na frente que define `x-forwarded-for`. Sem proxy, deixe desligado: o cabeçalho seria aceito de qualquer um |

## Subir

```sh
docker run --rm --env-file producao.env farol /app/bin/migrate
docker run -d --env-file producao.env -p 127.0.0.1:4000:4000 farol
```

A porta fica só em `127.0.0.1`: quem atende a internet é o proxy com TLS na frente. Se a
porta do servidor ficar aberta direto, qualquer um manda o `x-forwarded-for` que quiser.

A migração cria a extensão `postgis`; o usuário do banco precisa poder criá-la (ou ela já
precisa existir).

`GET /api/saude` responde `{"status":"ok"}` quando o servidor alcança o banco.

## Depois de subir

1. No app, **Criar um grupo**: informe `https://<PHX_HOST>` e o segredo de instalação.
2. Mande o convite para os outros aparelhos em até 24 horas; depois disso o grupo tranca sozinho.

## O que conferir no ar

- `http://` redireciona para `https://` e a resposta traz `strict-transport-security`.
- Banco inacessível de fora.
- Um só nó: os limites de tentativa ficam em memória. Com mais de um nó o limite efetivo se multiplica.
- Backup do banco cifrado e com acesso restrito: ele guarda onde as pessoas estiveram nos últimos dias.
