<p align="center">
  <img src="docs/marca/banner.svg" alt="Farol: onde cada um está" width="640">
</p>

# Farol

App Android que mostra num mapa onde estão os aparelhos de um grupo pequeno: os meus e os de quem eu convido. Mostra também se cada um está parado ou em movimento, em que lugar está e que percursos fez.

É de uso pessoal. Eu usava um app pronto pra isso, que foi ficando pesado, com anúncio e com as funções úteis atrás de assinatura, e num celular de entrada mal abria. O Farol faz só o que eu uso e foi escrito pra gastar pouca bateria.

Não está na Play Store e não tem cadastro aberto. O APK sai deste repositório e o servidor é o meu. Pra rodar um servidor próprio, o passo a passo está em [docs/DEPLOY.md](docs/DEPLOY.md).

## O que faz

- Mapa com a posição de cada aparelho do grupo, atualizada em tempo real enquanto o app está aberto.
- Estado de cada aparelho: parado, andando ou em veículo, em que lugar está, quando foi visto e a bateria.
- Lugares (casa, trabalho) com raio de 10 a 40 m. Com eles o estado passa a dizer "Em Casa há 2 h".
- Percursos detectados sem ninguém apertar iniciar: origem, destino, duração, distância, velocidade média e máxima, com o traçado no mapa.
- Histórico por dia, até dez dias. O servidor apaga o que passa disso.
- Recados curtos entre aparelhos do grupo, que chegam em segundos mesmo com a tela bloqueada.
- Avisos ao grupo quando alguém chega a um lugar ou sai dele, e quando a bateria de alguém cai a 10%.
- Quem fica mais de três horas sem dar notícia aparece como "Sem sinal", em vez de continuar parado no último lugar.
- Nome e foto por aparelho, e atualização pelo próprio app.

Não tem anúncio, analytics nem serviço de push de terceiros.

O app mostra quatro tipos de notificação: o recado de alguém do grupo; os avisos de chegada, saída e bateria, num canal próprio que dá pra desligar nas configurações do Android; a do percurso em andamento, que o Android exige enquanto o GPS está ligado; e uma fixa e silenciosa, que mantém aberta a conexão por onde recados e avisos chegam. Essa conexão gasta um pouco de bateria. Foi a troca que fiz pra não usar o push do Google.

## Como funciona

```
Android (APK)
├── Interface em React, dentro da WebView do Capacitor
├── Mapa em MapLibre GL JS
└── Kotlin
    ├── localização: cerca + reconhecimento de atividade, GPS só em percurso
    ├── fila local e envio em lote, sem depender da WebView
    └── chave do aparelho no Android Keystore, assinando cada requisição

Servidor (Elixir + Phoenix)
├── API JSON e um canal por grupo
├── estado de cada aparelho, lugares, percursos, histórico
└── Postgres + PostGIS, com limpeza diária
```

### Bateria

O GPS só fica ligado durante um percurso.

Com o aparelho parado, o app arma uma cerca de 150 m em volta da posição atual e pede ao Android que avise quando a atividade mudar. Quando o aparelho sai da cerca ou entra em veículo, sobe um serviço em primeiro plano que lê o GPS a cada poucos segundos. Depois de quatro minutos no mesmo lugar o serviço encerra, uma cerca nova é armada e o GPS desliga.

Parar num semáforo não encerra o percurso, porque o critério é o tempo parado no mesmo lugar. Com a bateria em 10% o GPS é desligado mesmo durante um percurso, e volta quando ela chega a 15%.

A decisão do que ligar e desligar fica numa máquina de estados em Kotlin puro, sem dependência do Android, coberta por testes de unidade.

### Mapa

MapLibre GL JS. Cada aparelho é um marcador com a foto ou a inicial do nome. Tocar nele aproxima o mapa e abre um cartão com a velocidade ou o lugar, há quanto tempo, a bateria e o último percurso. O estilo é em tons de cinza e os tiles vêm do OpenFreeMap.

### Acesso

Não há e-mail nem senha. Entra no grupo quem tem a chave do grupo, que eu envio como um link comum (`https://servidor/entrar#chave`). Com o app instalado, o link abre a tela de entrada; sem o app, leva ao download. A chave fica depois do `#`, parte do endereço que o navegador não envia ao servidor. O servidor guarda só o hash dela.

O link costuma ficar guardado na conversa em que foi enviado. Por isso o grupo para de aceitar aparelhos novos 24 horas depois, toda entrada aparece para o grupo inteiro, e qualquer membro pode trocar a chave ou remover um aparelho.

Depois da entrada, a identidade é o aparelho. Ele gera um par de chaves no Android Keystore e assina cada requisição, e o servidor confere com a chave pública. A chave privada não sai do Keystore e o JavaScript da interface não tem acesso a ela: as chamadas à API são feitas em código nativo. Abrir o app exige a digital ou o bloqueio de tela.

Criar um grupo pede só um nome. Há uma cota diária de grupos novos, por origem e no servidor inteiro.

### Percursos

O servidor decide o início e o fim de cada percurso pelas posições que recebe. Distância e traçado são calculados no PostGIS. A velocidade máxima vem de uma janela de três leituras, pra que um pico isolado do GPS não entre como máxima. Deslocamento com menos de 500 m ou abaixo de 24 km/h não conta como percurso.

### Avisos

O servidor confere cada posição que chega e avisa os outros aparelhos do grupo, pelo mesmo caminho dos recados:

- **Chegou a um lugar:** a posição cai dentro dele com o aparelho parado ou devagar. Passar de carro em frente não conta.
- **Saiu de um lugar:** a posição cai fora e o aparelho está em movimento. Uma leitura ruim de quem continua parado não conta.
- **Bateria:** uma vez quando cai a 10%, e de novo só depois de passar de 20%.

Posição que ficou na fila do aparelho e subiu mais de 15 minutos depois não gera aviso. Como o servidor só confere quando recebe posição, ele não tem como avisar que alguém sumiu: o "Sem sinal" é calculado no app, pela hora da última notícia.

### Foto

A foto é recortada e reduzida no aparelho antes do envio. O servidor confere o tipo pelo conteúdo do arquivo, recodifica em dois tamanhos pequenos e descarta o original com os metadados. Foto de celular costuma trazer no EXIF a coordenada de onde foi tirada.

### Banco que dorme

O banco fica no plano gratuito do Neon, que suspende depois de cinco minutos sem consulta e tem uma cota mensal de horas ligado. Pra caber na cota, o servidor evita consultar o banco quando ninguém está usando o app:

- a rota de saúde, que a hospedagem chama a cada cinco segundos, não consulta o banco;
- a conexão de recados, que cada aparelho reabre a cada 14 minutos, usa o que o servidor já tem em memória;
- as conexões paradas não mandam sinal de vida ao banco.

A primeira requisição depois de o banco dormir espera ele acordar, de meio segundo a alguns segundos. Enquanto isso o app já mostra o último grupo, os lugares e os percursos que tinha guardado, e atualiza quando a resposta chega.

## Rodando local

Precisa de Erlang, Elixir, bun e Node (versões no `.tool-versions`), Docker, JDK 21 e o Android SDK.

```sh
scripts/setup.sh
```

O script liga os hooks do git, sobe o Postgres com PostGIS (só em `127.0.0.1`) e instala as dependências. Depois:

```sh
# servidor
cd backend
mix phx.server

# app no emulador ou em um aparelho por USB
cd frontend
PUBLIC_API_URL=http://127.0.0.1:4000 bun run apk:debug
adb install -r android/app/build/outputs/apk/debug/app-debug.apk
adb reverse tcp:4000 tcp:4000
```

O endereço do servidor é definido na montagem (`PUBLIC_API_URL`); sem ele o app aponta para o servidor publicado. No app, **Criar um grupo**. Sem TLS, só o build de depuração conecta.

A tela **Diagnóstico** mostra o estado da coleta, a fila de envio e quantas vezes o GPS ligou. No build de depuração ela também simula eventos de atividade.

Testes:

```sh
cd backend && mix precommit                              # compila, formata, credo, testes
cd frontend && bun run check && bun test                 # biome, tipos, testes
cd frontend/android && ./gradlew testDebugUnitTest       # máquina de estados
```

## Publicar

O servidor roda no Render, em Docker, e o banco no Neon, os dois em plano gratuito. O passo a passo e as variáveis de ambiente estão em [docs/DEPLOY.md](docs/DEPLOY.md).

Um push na `main` dispara o CI. Só depois que ele passa por inteiro o servidor é publicado e o APK de release é montado, assinado e colocado na release [`apk-latest`](https://github.com/br1ansouza/farol/releases/tag/apk-latest). Depois de instalado uma vez, o app procura e instala sozinho as versões seguintes, e por isso um build que não passou no CI não pode chegar à release.

Se o servidor estiver em repouso, o app avisa "Ligando o servidor" e tenta de novo sozinho.

A revisão de segurança, com os achados corrigidos e os riscos aceitos, está em [SECURITY-REVIEW.md](SECURITY-REVIEW.md).

## O que ainda falta

- Medir a bateria em um dia de uso num aparelho de entrada. Sem esse número a parte de localização não está concluída.
- Conferir no painel do Neon quantas horas por dia o banco fica ligado depois das mudanças descritas em "Banco que dorme".
- Tiles do mapa próprios. Hoje vêm do OpenFreeMap, que enxerga quais regiões são baixadas.
