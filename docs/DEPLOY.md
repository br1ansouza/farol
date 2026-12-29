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

1. **Neon:** criar o projeto na região Ohio e pegar as duas strings de conexão: a **com
   pooler** (host com `-pooler`), que o servidor usa, e a **direta**, que só a migração usa.
   Nas duas, trocar o esquema para `ecto://` e tirar os parâmetros depois do `?`. A migração
   cria a extensão `postgis` sozinha. No compute, fixar o tamanho em 0,25 CU (mínimo e
   máximo): o plano gratuito escala até 2 CU, e um pico gasta a cota oito vezes mais rápido.
2. **Render:** criar o serviço pelo Blueprint (`render.yaml`) ou pela API. Pela API,
   `generateValue` não existe: `SECRET_KEY_BASE` é gerado na máquina e enviado junto.
3. Preencher `DATABASE_URL` (a com pooler), `DATABASE_URL_DIRETA` (a direta) e `PHX_HOST`
   com o domínio que o Render deu, sem `https://`. O nome `farol-api` já existia; o serviço
   ficou em `farol-api-vtcz.onrender.com`.
4. Depois do primeiro deploy, conferir `https://farol-api-vtcz.onrender.com/api/saude`. A
   rota diz só que o servidor está de pé. Se a migração falhar, o servidor nem sobe; para
   ver o banco respondendo, crie um grupo pelo app.
5. O app já sai montado apontando para esse endereço (`PUBLIC_API_URL`, lido na montagem em
   `frontend/rsbuild.config.ts`). **Criar um grupo** não pede segredo: gera a chave do grupo.

O serviço acompanha a branch `main`. Quem publica é o workflow `Deploy`: quando o `CI`
termina com sucesso em um push na `main`, ele pede o deploy daquele commit pela API do
Render, espera entrar no ar e confere `/api/saude`. O deploy automático do Render não serve
aqui: o serviço foi criado pela API e o Render não recebe aviso de push deste repositório.
Em **Settings > Auto-Deploy**, deixar **Off**.

O workflow precisa de dois segredos no repositório: `RENDER_API_KEY` (Account Settings >
API Keys, no Render) e `RENDER_SERVICE_ID` (o `srv-...` que aparece no endereço do painel
do serviço). Sem eles o job falha dizendo qual falta. Dá para disparar à mão em
**Actions > Deploy > Run workflow**; ele só publica a ponta da `main`.

O APK segue a mesma regra: o workflow `APK` roda quando o `CI` termina com sucesso em um
push na `main`. O disparo manual dele confere antes se todos os checks do commit passaram.

### Cota do Neon

O plano gratuito dá 100 CU-horas por projeto por mês e suspende o banco depois de cinco
minutos sem consulta. A 0,25 CU, são cerca de 13 horas ligado por dia. Ligado o dia inteiro,
a cota acaba em uns 17 dias e o banco fica suspenso até o mês seguinte.

Com o app em segundo plano e o aparelho parado, o Android guarda as posições
na fila local e agenda o envio para o próximo minuto 00 ou 30. O sistema pode
atrasar o trabalho. A primeira posição, mudanças de estado e leituras com o
app na tela continuam pedindo envio imediato. Com duas janelas de cinco minutos
por hora a 0,25 CU, só os batimentos somariam 31 CU-h em 31 dias se todos
os aparelhos enviassem juntos. Confira o consumo real após atualizar todos.

O que o servidor faz para o banco conseguir dormir:

- `/api/saude` não consulta o banco. O Render chama essa rota a cada cinco segundos.
- O fluxo de recados, que cada aparelho reabre a cada 14 minutos, identifica o aparelho e
  responde "há recado pendente?" pelo que está em memória.
- As conexões paradas não mandam sinal ao banco (`idle_interval` de seis horas, em
  `config/runtime.exs`). O padrão é um sinal por segundo em cada conexão.
- Depois de quatro minutos sem consulta, a requisição seguinte testa cada conexão antes de
  usá-la (`Farol.Banco`): a que o Neon derrubou ao suspender é refeita ali.

Para conferir, no painel do Neon, em **Monitoring**, o gráfico de compute tem que mostrar
períodos suspensos, principalmente de madrugada. Se ele ficar ligado direto, procure nos
logs do Render por `Postgrex.Protocol` seguido de `disconnected`: linhas assim a cada cinco
ou seis minutos indicam que o Neon fecha as conexões ao suspender e o servidor as reabre na
hora, acordando o banco de novo. Nesse caso o pool precisa passar a abrir conexão só quando
há consulta, o que ainda não está feito.

Qualquer rota sem credencial que consulta o banco (entrar, criar grupo, assinatura inválida
de um identificador bem formado) acorda o banco. Um estranho insistente consegue gastar a
cota; os limites por origem reduzem isso, não impedem.

Conferir no ar se o limite de tentativas enxerga o endereço de quem chama: dez entradas
erradas seguidas do mesmo aparelho devem responder 429. Se não responderem, o proxy do
Render não é o último salto de `x-forwarded-for` e `PROXY_CONFIAVEL` precisa de ajuste.

Esse teste sozinho não basta. Se o último salto for um endereço compartilhado (a borda da
Cloudflare ou o balanceador do Render), o 429 também aparece, só que para todo mundo que
passa pelo mesmo salto. Logo depois do 429, tente entrar de outra rede (o 4G de um
celular): tem que passar na primeira tentativa. Se também der 429, a cota por origem está
contando o proxy, não a pessoa.

## Em outro lugar

O servidor é uma imagem Docker comum; fora do Render, o que segue basta.

## Imagem

```sh
docker build -t farol backend
```

## Variáveis de ambiente

| Variável | Obrigatória | Para quê |
|---|---|---|
| `DATABASE_URL` | sim | `ecto://usuario:senha@host/banco`, em um Postgres com a extensão PostGIS disponível. Pode ser a de um pooler em modo transação (PgBouncer) |
| `DATABASE_URL_DIRETA` | não | Conexão direta, usada só pela migração. Necessária quando `DATABASE_URL` aponta para um pooler |
| `SECRET_KEY_BASE` | sim | Gere com `mix phx.gen.secret` |
| `PHX_HOST` | sim | Domínio público do servidor |
| `PORT` | não | Padrão 4000 |
| `DATABASE_SSL` | não | `true` quando o banco exige TLS |
| `POOL_SIZE` | não | Padrão 10. Com banco que dorme, 3: cada conexão é testada depois de um tempo parado |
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

`GET /api/saude` responde `{"status":"ok"}` quando o servidor está de pé. Ela não consulta o
banco.

## Depois de subir

1. Monte o app com `PUBLIC_API_URL=https://<PHX_HOST>`.
2. No app, **Criar um grupo**. A cota de grupos por dia fica em `config :farol, grupos_por_dia`.
2. Mande o convite para os outros aparelhos em até 24 horas; depois disso o grupo tranca sozinho.

## Link do convite

O convite é `https://<PHX_HOST>/entrar#chave`. Para o Android abrir esse link direto no app,
o servidor publica `/.well-known/assetlinks.json` com o pacote e a impressão digital SHA-256
do certificado que assina o APK (`config :farol, :app_android`). Quem montar o app com outro
certificado troca a impressão ali: ela sai em `apksigner verify --print-certs`. Sem essa
verificação o link continua funcionando, passando pela página do convite.

## O que conferir no ar

- `http://` redireciona para `https://` e a resposta traz `strict-transport-security`.
- Banco inacessível de fora.
- Um só nó: os limites de tentativa ficam em memória. Com mais de um nó o limite efetivo se multiplica.
- Backup do banco cifrado e com acesso restrito: ele guarda onde as pessoas estiveram nos últimos dias.
