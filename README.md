<div align="center">

<img src="docs/marca/banner.svg" alt="Farol: onde cada um está" width="560">

**App Android que mostra num mapa onde está cada aparelho de um grupo pequeno.**

Lugares, percursos detectados sozinhos e recados curtos, gastando pouca bateria.
Sem anúncio, sem cadastro e sem serviço de terceiros no meio.

[![CI](https://github.com/br1ansouza/farol/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/br1ansouza/farol/actions/workflows/ci.yml)
[![Elixir](https://img.shields.io/badge/Elixir-4B275F?logo=elixir&logoColor=white)](https://elixir-lang.org)
[![Phoenix](https://img.shields.io/badge/Phoenix-FD4F00?logo=phoenixframework&logoColor=white)](https://www.phoenixframework.org)
[![PostGIS](https://img.shields.io/badge/PostGIS-336791?logo=postgresql&logoColor=white)](https://postgis.net)
[![Kotlin](https://img.shields.io/badge/Kotlin-7F52FF?logo=kotlin&logoColor=white)](https://kotlinlang.org)
[![React](https://img.shields.io/badge/React%2019-20232A?logo=react&logoColor=61DAFB)](https://react.dev)
[![Capacitor](https://img.shields.io/badge/Capacitor-119EFF?logo=capacitor&logoColor=white)](https://capacitorjs.com)

[**Baixar o APK →**](https://github.com/br1ansouza/farol/releases/tag/apk-latest)

<br>

<img src="docs/telas/demo.gif" width="270" alt="Um aparelho em movimento no mapa, o percurso de outro e o histórico do dia">

</div>

<br>

Projeto pessoal, de uso real. Eu usava um app pronto pra isso, que foi ficando pesado, cheio de anúncio e com as funções úteis atrás de assinatura; num celular de entrada mal abria. O Farol faz só o que eu uso.

## Telas

<table>
  <tr>
    <td align="center"><img src="docs/telas/mapa.png" width="210" alt="Mapa com os quatro aparelhos do grupo"><br><sub><b>Mapa</b><br>Quem está onde, em tempo real</sub></td>
    <td align="center"><img src="docs/telas/movimento.png" width="210" alt="Cartão de um aparelho em movimento, com a velocidade"><br><sub><b>Em movimento</b><br>Velocidade, bateria e último percurso</sub></td>
    <td align="center"><img src="docs/telas/percurso.png" width="210" alt="Traçado de um percurso no mapa"><br><sub><b>Percurso</b><br>Duração, distância, média e máxima</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/telas/historico.png" width="210" alt="Histórico de um dia, com percursos de carro e a pé"><br><sub><b>Histórico</b><br>Dez dias, de carro e a pé</sub></td>
    <td align="center"><img src="docs/telas/recado.png" width="210" alt="Carrossel de recados prontos"><br><sub><b>Recados</b><br>Um toque, chega em segundos</sub></td>
    <td align="center"><img src="docs/telas/lugares.png" width="210" alt="Lista de lugares do grupo"><br><sub><b>Lugares</b><br>"Em Casa há 2 h"</sub></td>
  </tr>
</table>

<sub>Capturas no emulador, com nomes e trajetos inventados.</sub>

## Na tela inicial, sem abrir o app

O Farol tem widgets. Dá para saber onde a pessoa está só de olhar para a tela inicial do celular.

<div align="center">

<img src="docs/telas/widgets.gif" width="380" alt="Três widgets de pessoa em uma linha: Ana em casa, Caio em movimento de carro a 62 km/h e Eva andando, cada um com uma cena animada">

<img src="docs/telas/widget-casa.gif" width="380" alt="Widget de pessoa em tamanho maior: Ana em casa, com a casa de janela acesa, fumaça na chaminé e céu de noite">

</div>

- **Pessoa**: foto, onde está, desde quando e a bateria. Em casa aparece a casa de janela acesa; em outro lugar salvo, o marcador; andando, alguém caminhando; em veículo, o carro na estrada.
- **Grupo**: um rosto por aparelho, com a situação de cada um em uma linha.
- **Percursos de hoje**: quilômetros do dia e o último percurso.

Os três mudam de arrumação conforme o tamanho, de uma linha de altura até o quadrado grande, em tema claro e escuro.

Não custam bateria por existir. O widget não tem relógio próprio: busca os dados de carona, logo depois de um envio de posição ou quando o app sai da tela. A cena anima por alguns segundos cada vez que a tela inicial aparece e depois descansa.

## O que faz

**Mapa em tempo real.** Cada aparelho é um marcador com a foto ou a inicial. O cartão dele diz se está parado, a pé ou em veículo, em que lugar, há quanto tempo e com quanta bateria.

**Percursos sem apertar iniciar.** O servidor separa as posições que chegam em paradas e viagens: ficar dez minutos no mesmo lugar encerra a viagem, e a volta é outra. Cada uma, de veículo ou a pé, guarda origem, destino, duração, distância, tempo parado, velocidade média e máxima, com o traçado no mapa.

**Lugares.** Casa, trabalho e o que mais fizer sentido, com raio de 10 a 40 m. O grupo é avisado quando alguém chega ou sai.

**Recados.** Frases prontas num carrossel, sem texto livre: o app não é de conversa. Chegam em segundos mesmo com a tela bloqueada.

**Avisos.** Chegada e saída de lugar, bateria em 10% e permanência de 7, 14 e 30 dias no mesmo lugar. Quem fica três horas sem dar notícia aparece como "Sem sinal".

**Histórico.** Dez dias, por dia. O servidor apaga o que passa disso.

**Widgets.** Pessoa, grupo e percursos de hoje na tela inicial, com cena animada para quem está em casa, em um lugar salvo, andando ou em veículo.

## Como funciona

```mermaid
flowchart LR
  K["Kotlin<br>localização, fila, chave"] -->|lotes assinados| P["Phoenix<br>API + canal por grupo"]
  W["React na WebView<br>MapLibre GL JS"] <-->|tempo real| P
  P --> B[("Postgres + PostGIS")]
```

**Bateria primeiro.** O GPS só liga durante um percurso. Parado, o app arma uma cerca de 150 m e espera o Android avisar que o aparelho saiu dela; aí lê posições de rede, e só quando o deslocamento ou o sensor de atividade mostram um veículo sobe o serviço com GPS. Quatro minutos no mesmo lugar desligam tudo de novo. A decisão fica numa máquina de estados em Kotlin puro, coberta por testes.

**Sem e-mail nem senha.** Entra no grupo quem recebe o link do convite; a chave vai depois do `#`, que o navegador não envia ao servidor. Daí em diante a identidade é o aparelho: ele gera um par de chaves no Android Keystore e assina cada requisição em código nativo, fora do alcance do JavaScript. O grupo tranca sozinho 24 horas depois de criado.

**Percursos pelas posições.** Quem diz onde a viagem começa e acaba é a posição, não o estado que o aparelho informa: ele erra, e a posição não. Parada é ficar dez minutos num raio de 150 m; o que há entre duas paradas é a viagem. A distância inclui o trecho que a cerca demorou a avisar, a partida é estimada pelo ritmo dos primeiros minutos, e a máxima vem de uma janela de três leituras, pra um pico isolado de GPS não virar recorde. Os percursos ficam gravados no banco, com trava por aparelho, e podem ser refeitos inteiros a partir das posições guardadas.

**Sem push de terceiros.** Recados e avisos chegam por uma conexão que o próprio app mantém aberta com o servidor. Custa um pouco de bateria; foi a troca pra não depender do Firebase.

**Hospedagem gratuita.** O banco suspende depois de cinco minutos sem consulta e tem cota mensal de horas. O servidor evita acordá-lo à toa: a rota de saúde não consulta o banco e o que se repete o dia inteiro é respondido de memória. O app abre com o que tinha guardado e atualiza por trás.

A revisão de segurança, com os achados e os riscos aceitos, está em [SECURITY-REVIEW.md](SECURITY-REVIEW.md).

## Stack

| | |
| --- | --- |
| App | React 19, TypeScript, Rsbuild, Tailwind CSS 4, MapLibre GL JS, Capacitor 9 |
| Nativo | Kotlin: localização, fila de envio, Keystore, notificações e atualização |
| Servidor | Elixir, Phoenix (API JSON e canais) |
| Banco | PostgreSQL + PostGIS |
| Qualidade | ExUnit, Credo, Dialyzer, Sobelow, `bun test`, Biome, JUnit, gitleaks |
| Hospedagem | Render (Docker), Neon, GitHub Releases |

## Rodando local

Precisa de Erlang, Elixir, bun e Node (versões no `.tool-versions`), Docker, JDK 21 e o Android SDK.

```sh
scripts/setup.sh          # hooks do git, Postgres com PostGIS e dependências

cd backend && mix phx.server

# em outro terminal: app no emulador ou em um aparelho por USB
cd frontend
PUBLIC_API_URL=http://127.0.0.1:4000 bun run apk:debug
adb install -r android/app/build/outputs/apk/debug/app-debug.apk
adb reverse tcp:4000 tcp:4000
```

No app, **Criar um grupo**. A tela **Diagnóstico** mostra o estado da coleta e, no build de depuração, simula eventos de atividade.

<details>
<summary>Testes</summary>

```sh
cd backend && mix precommit                           # compila, formata, credo, testes
cd frontend && bun run check && bun test              # biome, tipos, testes
cd frontend/android && ./gradlew testDebugUnitTest    # máquina de estados
```

</details>

## Deploy

Um push na `main` passa pelo [CI](.github/workflows/ci.yml). Com tudo verde, o servidor é publicado no Render e o APK assinado vai para a release [`apk-latest`](https://github.com/br1ansouza/farol/releases/tag/apk-latest). O app instalado busca e instala sozinho as versões seguintes.

O passo a passo para subir um servidor próprio está em [docs/DEPLOY.md](docs/DEPLOY.md).

---

Feito por [Brian Souza](https://github.com/br1ansouza).
