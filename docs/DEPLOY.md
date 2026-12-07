# Publicar o servidor

O servidor é uma release do Phoenix em imagem Docker. Precisa de um Postgres **com PostGIS**
e de TLS na frente (o app só fala `https` e `wss` fora do build de depuração).

## Onde roda

No mesmo desenho do TrackRide, tudo em plano gratuito:

| Peça | Onde |
|---|---|
| Servidor (Docker) | Render, serviço `farol-api`, região Ohio |
| Postgres + PostGIS | Neon, região AWS US East 2 (Ohio), a mesma do Render |
| APK | GitHub Releases (`apk-latest`) |

O plano gratuito do Render dorme depois de 15 minutos sem tráfego e leva cerca de um minuto
para acordar. O app mostra "Ligando o servidor" e tenta de novo sozinho; as posições ficam
na fila do aparelho e sobem quando ele responde.

### Passo a passo

1. **Neon:** criar o projeto na região Ohio e pegar a string de conexão **direta** (não a de
   pool: a migração usa trava de sessão). Trocar o esquema para `ecto://` e tirar os
   parâmetros depois do `?`. A migração cria a extensão `postgis` sozinha.
2. **Render:** criar o serviço pelo Blueprint (`render.yaml`) ou pela API. Pela API,
   `generateValue` não existe: `SECRET_KEY_BASE` e `SEGREDO_DE_INSTALACAO` são gerados na
   máquina e enviados junto.
3. Preencher `DATABASE_URL` (do Neon) e `PHX_HOST` com o domínio que o Render deu, sem
   `https://`. O nome `farol-api` já existia; o serviço ficou em
   `farol-api-vtcz.onrender.com`.
4. Depois do primeiro deploy, conferir `https://farol-api-vtcz.onrender.com/api/saude`.
5. O app já sai montado apontando para esse endereço (`PUBLIC_API_URL`, lido na montagem em
   `frontend/rsbuild.config.ts`). Em **Criar um grupo**, informar só o valor de
   `SEGREDO_DE_INSTALACAO`.

O serviço acompanha a branch `main`. Se o deploy automático não disparar depois de um
merge, usar **Manual Deploy** no painel.

Conferir no ar se o limite de tentativas enxerga o endereço de quem chama: dez entradas
erradas seguidas do mesmo aparelho devem responder 429. Se não responderem, o proxy do
Render não é o último salto de `x-forwarded-for` e `PROXY_CONFIAVEL` precisa de ajuste.

## Em outro lugar

O servidor é uma imagem Docker comum; fora do Render, o que segue basta.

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

1. Monte o app com `PUBLIC_API_URL=https://<PHX_HOST>`.
2. No app, **Criar um grupo**: informe o segredo de instalação.
2. Mande o convite para os outros aparelhos em até 24 horas; depois disso o grupo tranca sozinho.

## O que conferir no ar

- `http://` redireciona para `https://` e a resposta traz `strict-transport-security`.
- Banco inacessível de fora.
- Um só nó: os limites de tentativa ficam em memória. Com mais de um nó o limite efetivo se multiplica.
- Backup do banco cifrado e com acesso restrito: ele guarda onde as pessoas estiveram nos últimos dias.
