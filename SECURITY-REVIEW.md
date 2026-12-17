# Revisão de segurança

Data: 07/12/2026. Escopo: servidor (`backend/`), interface (`frontend/src`), código nativo
Android (`frontend/android/app/src/main`), workflows do GitHub e guia de publicação.

A revisão foi feita por um agente separado, que não participou da implementação, com acesso
só de leitura ao repositório. Ele leu o código, rodou a suíte e escreveu provas de conceito
fora do repositório, contra o banco de teste. Os achados abaixo foram corrigidos em seguida,
cada um com teste.

O que está em jogo: onde cada pessoa do grupo está, agora e nos últimos dias. O repositório
é público e o servidor fica na internet, então nada aqui depende de esconder rota ou formato.

## Resultado

Nenhum achado crítico ou alto. O isolamento entre grupos resistiu em todos os endpoints e
no canal: toda consulta parte do aparelho autenticado e do grupo dele, e "não existe" e "é
de outro grupo" respondem igual.

| # | Severidade | Achado | Situação |
|---|---|---|---|
| M1 | Média | Remover um aparelho não invalidava a chave do grupo: o removido voltava com o convite antigo, ou com um que gerou antes de sair | Corrigido: remover outro aparelho troca a chave e tranca o grupo |
| M2 | Média | Com proxy confiável, o IP usado no limite vinha do começo de `x-forwarded-for`, que o cliente controla | Corrigido: vale o último salto; o guia de publicação expõe a porta só em `127.0.0.1` |
| M3 | Média | O contador global de entrada contava qualquer tentativa: cerca de vinte endereços bastavam para ninguém mais entrar em grupo nenhum | Corrigido: só conta chave bem formada que falhou; IPv6 conta por /64; criar grupo ganhou contador global |
| M4 | Média | O receptor de eventos de localização era exportado: outro app no aparelho podia mandar posição ou atividade forjada | Corrigido: não exportado |
| B1 | Baixa | Assinatura ECDSA espelhada (r, n − s) passava como requisição nova, dando uma repetição extra | Corrigido: o controle de repetição trata as duas formas como uma |
| B2 | Baixa | Token do socket aparecia no log de conexão e valia para mais de uma conexão em 60 s | Corrigido: fora do log e de uso único |
| B3 | Baixa | Auto-merge do Dependabot leva atualização minor e patch para a `dev` sem leitura humana | Risco aceito, ver abaixo |
| B4 | Baixa | Nome limitado em grafemas, não em tamanho: marcas empilhadas transbordavam a tela e causavam erro interno | Corrigido: teto em bytes |
| B5 | Baixa | Bytes da foto chegavam a carregadores da biblioteca de imagem fora da lista aceita (SVG, GIF) antes da recusa | Corrigido: assinatura do arquivo conferida antes de decodificar |
| B6 | Baixa | A última posição de um aparelho inativo nunca expirava; o cache da interface não era apagado quando a remoção era percebida em segundo plano | Corrigido nos dois lados |
| B7 | Baixa | Convite podia pré-preencher um servidor disfarçado (`https://nome-conhecido@outro.host`) | Corrigido: endereço estrito e host exibido antes de entrar |

Também corrigidos: erro interno ao criar grupo com chave pública repetida; teto da foto
alinhado ao limite do corpo da requisição; resposta de erro sem criar átomo em tempo de execução.

## Riscos aceitos

- **Auto-merge do Dependabot (B3).** Minor e patch entram sozinhos na `dev` depois dos
  checks. O que chega à `main`, de onde sai o APK assinado, passa por PR lido por uma pessoa.
- **Sem papel de administrador.** Qualquer membro tranca, destranca, gera convite e remove
  aparelhos. É um grupo pequeno de pessoas que se conhecem; toda ação aparece para todos.
- **Tiles de terceiro.** O mapa baixa do OpenFreeMap, que enxerga o IP e a região vista.
- **Um nó só.** Limites de tentativa e controle de repetição ficam em memória: reiniciar o
  servidor zera os contadores e assinaturas dos últimos dois minutos voltam a valer.
- **Aparelho sem bloqueio de tela** abre o app direto: não há PIN próprio.
- **Cache local.** A interface guarda o último estado do grupo, os lugares (com a coordenada
  de casa e de trabalho) e o resumo dos percursos no armazenamento privado da WebView para
  abrir sem espera. Sai ao deixar o grupo.
- **Aparelho em memória no servidor.** O fluxo de recados identifica o aparelho pelo que
  está em memória (id, grupo e chave pública), por até seis horas. A remoção apaga a entrada
  na hora; se uma remoção coincidir com a leitura do banco, o removido ainda consegue abrir
  o fluxo até a entrada vencer. O fluxo só diz "há recado", e recado para ele não existe mais.

## O que foi conferido e estava certo

- Assinatura cobre os bytes brutos do corpo, o caminho com a consulta e o horário; cabeçalho
  duplicado é recusado; chave pública restrita a P-256.
- De quem é a posição vem da assinatura, nunca do corpo. Faixas validadas, lote limitado.
- Consultas SQL escritas à mão usam parâmetros, sem interpolação.
- Chave do grupo com 256 bits, só o hash guardado; tranca automática em 24 h; limite de
  aparelhos protegido contra corrida.
- Socket só por WebSocket, origem conferida, `connect` e `join` consultam o banco, o canal
  não aceita mensagem do aparelho, a remoção derruba a conexão.
- Erros genéricos para fora; coordenadas, chave, segredo, assinatura e foto fora do log;
  `no-store` nas respostas autenticadas; HSTS em produção; sem cookie nem sessão.
- Imagem Docker roda sem privilégio e sem segredo embutido.
- No Android: chave no Keystore e não exportável; a WebView nunca recebe a credencial;
  sem tráfego em texto claro no release; depuração da WebView desligada; atualizador com
  endereço fixo, hash conferido e autenticidade garantida pela assinatura do Android.
- Sem `innerHTML` nem `eval` na interface; nomes renderizados como texto.
- Actions fixadas por SHA, permissões mínimas, nenhum segredo no repositório nem no histórico.

## O que não foi coberto

- Teste em aparelho físico. O achado M4 saiu da leitura do manifesto.
- Servidor publicado: proxy, TLS, banco e logs do provedor.
- Carga, fuzzing de imagens e medição de tempo de resposta em rede real.
- Auditoria do binário pré-compilado da biblioteca de imagem.

Revisão de código e testes automatizados não equivalem a um pentest. Antes de abrir o app
para gente de fora, vale um teste feito por terceiros.

## Segunda passada

Data: 07/12/2026, depois da primeira. Escopo: o mesmo código, as rotas expostas, as
dependências travadas (Hex, npm, Gradle, imagens Docker, Actions) contra os avisos
publicados até a data, e a configuração do repositório no GitHub. Sem acesso ao painel do
Render nem do Neon.

Nenhum achado crítico ou alto. O isolamento entre grupos continuou de pé.

| # | Severidade | Achado | Situação |
|---|---|---|---|
| S1 | Média | Assinatura válida, mas fora do prazo ou repetida, respondia 401, e o app trata 401 como "fui removido": apaga a credencial e sai do grupo sem volta. Bastava o relógio do aparelho errar mais de dois minutos, ou a rede reenviar sozinha uma requisição que o servidor já tinha atendido | Corrigido no servidor: 400 e 409. 401 ficou só para aparelho desconhecido e assinatura que não confere |
| S2 | Baixa | Grupo de onde todos saíram ficava no banco para sempre, com os lugares (coordenada de casa e de trabalho) | Corrigido: o grupo é apagado quando sai o último aparelho; a limpeza diária apaga os que já estavam órfãos |
| S3 | Baixa | Erlang/OTP 29.1.2 e Elixir 1.20.4 estavam uma versão atrás das correções de segurança (29.1.3, 1.20.5) | Atualizado, com a imagem base Debian. Nenhuma das falhas corrigidas era alcançável de fora neste servidor |
| S4 | Média | A `main` aceita merge sem esperar os checks: o PR #34 entrou com o CI rodando, e o job `build` terminou em falha. É da `main` que saem o deploy e o APK assinado | Em parte: o APK e o deploy agora esperam o CI passar na `main`. A regra da branch continua aberta, então um merge com CI quebrado ainda entra, só não é publicado |
| S5 | Média | Alertas e atualizações de segurança do Dependabot desligados: aviso novo só aparece no próximo push | Aberto: configuração do repositório |
| S6 | Média | No Render, o último salto de `x-forwarded-for` pode ser um endereço compartilhado por muita gente. Se for, a cota por origem vale para todos juntos: dez chaves erradas de um estranho travam a entrada dos outros | A conferir no ar, ver `docs/DEPLOY.md` |
| S7 | Baixa | Rotas sem credencial consultam o banco sem limite: `/api/saude` e qualquer requisição com assinatura inválida de um identificador bem formado | Em parte: `/api/saude` não consulta mais o banco. A assinatura inválida continua consultando; com o banco em plano que cobra por hora ligado, isso também gasta a cota |
| S8 | Baixa | O contador global de entrada (M3) ainda enche com cerca de vinte endereços mandando chave bem formada e errada. A chave tem 256 bits: o contador não protege nada que o limite por origem já não proteja | Corrigido em 17/12/2026: o bloqueio somado de todas as origens saiu; fica só o limite por origem |

S1 não foi reproduzido em aparelho: saiu da leitura do servidor e do código Kotlin. O
reenvio automático é comportamento conhecido do cliente HTTP do Android em rede instável.

### Dependências e serviços

- `mix deps.audit`, `mix hex.audit` e `bun audit` sem achados nas versões travadas.
- Falhas de TLS do Erlang/OTP de 2026 (CVE-2026-55953, CVE-2026-89422, CVE-2026-124286)
  já estavam corrigidas na 29.1.2. As do Bandit, do Plug e do Plug.Crypto estão corrigidas
  nas versões em uso; a do Capacitor (CVE-2026-103922) não alcança a 9.1.0.
- As dez Actions estão fixadas no SHA que corresponde à tag indicada, e na última versão.
- Dependências do Gradle não têm auditoria automática no CI; ficam com o Dependabot.
- A libvips vem pré-compilada dentro do `vix` 0.44.1 (pacote `sharp-libvips` v8.18.8-rc1).
  As falhas de 2026 no leitor de EXIF e em TIFF para HEIF foram corrigidas até a 8.18.2;
  as outras são de carregadores que não aceitamos (CSV, matriz), e a foto só chega à
  biblioteca depois de conferida a assinatura do arquivo.
