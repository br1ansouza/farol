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
- **Cache local.** A interface guarda o último estado do grupo no armazenamento privado da
  WebView para abrir sem espera. Sai ao deixar o grupo.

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
