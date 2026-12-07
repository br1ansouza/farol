<p align="center">
  <img src="docs/marca/banner.svg" alt="Farol: onde cada um está" width="640">
</p>

# Farol

App Android pra saber onde estão meus aparelhos e os de quem eu coloco no grupo: quem está parado, quem está em movimento, em que lugar e que percursos fez.

Uso pessoal. Fiz porque o que eu usava ficou pesado, cheio de anúncio e com o que interessa atrás de assinatura. Em celular de entrada estava quase inutilizável. A ideia aqui é o contrário: leve, quieto e sem gastar bateria.

Não está na Play Store e não tem cadastro aberto. O APK sai do GitHub e o servidor é o meu.

## O que faz

- Mapa com a posição de cada aparelho do grupo, atualizando na hora enquanto o app está aberto.
- Estado de cada um: parado, andando ou em veículo, em que lugar está, quando foi visto e a bateria.
- Lugares com raio de até 20 m (casa, trabalho). O estado passa a dizer "Em Casa há 2 h".
- Percursos detectados sozinhos, sem ninguém apertar iniciar: origem, destino, duração, distância, velocidade média e máxima, com o traçado no mapa.
- Histórico por dia, até dez dias. Depois disso o servidor apaga.
- Nome e foto por aparelho. Atualização pelo próprio app.

Não tem anúncio, analytics nem serviço de push de terceiros. As notificações são três: o recado de alguém do grupo, que chega em segundos mesmo com a tela bloqueada; a do percurso em andamento, que o Android exige; e uma fixa e discreta, que mantém aberta a conexão por onde o recado chega. Essa conexão custa um pouco de bateria: é o preço de não depender do push do Google.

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

É o requisito número um. A regra é: **GPS ligado só enquanto há percurso.**

Parado, o aparelho não liga GPS nenhum. Ele arma uma cerca de 150 m em volta de onde está e pede ao Android para avisar quando a atividade mudar. Saiu da cerca ou entrou em veículo, aí sim sobe um serviço em primeiro plano com GPS a cada poucos segundos. Ficou quatro minutos no mesmo lugar, o serviço cai, uma cerca nova é armada e volta tudo a dormir.

Semáforo não encerra percurso: o que encerra é ficar parado no mesmo lugar pelo tempo configurado. Com a bateria em 10% o GPS é cortado mesmo em percurso, e só volta com 15%.

A decisão do que ligar fica numa máquina de estados em Kotlin puro, sem nada do Android, pra dar pra testar sem sair de casa.

### Mapa

MapLibre GL JS, todo em TypeScript, como no TrackRide. Cada aparelho é um marcador HTML com a foto ou a inicial; tocar aproxima o mapa e mostra a velocidade, ou onde a pessoa está e há quanto tempo. O estilo é em tons de cinza, com o contraste das ruas ajustado no próprio código.

### Acesso

Não tem e-mail, senha nem VPN. Entra no grupo quem tem a **chave do grupo**, que eu mando pelo WhatsApp como um link comum (`https://servidor/entrar#chave`). Com o app instalado, o link abre a tela de entrada; sem o app, leva para o download no GitHub. A chave vai depois do `#`, que o navegador não envia: o servidor não a recebe.

Como essa mensagem fica guardada no WhatsApp de todo mundo, a chave sozinha não basta pra sempre: o grupo tranca sozinho 24 horas depois, quem entra aparece pra todos, e dá pra trocar a chave ou remover um aparelho a qualquer momento. O servidor guarda só o hash da chave.

Depois de entrar, a identidade é o aparelho. Ele gera um par de chaves no Android Keystore e assina cada requisição; o servidor confere com a chave pública. A chave privada nunca sai do Keystore e a interface em JavaScript nunca toca nela: toda chamada à API é feita em código nativo. Pra abrir o app, digital ou o bloqueio de tela.

Criar um grupo não pede nada além do nome: o app gera a chave daquele grupo na hora, e é ela que eu compartilho. Pra ninguém encher o servidor de grupos, há uma cota por dia, por origem e no servidor inteiro.

### Percursos

O servidor decide início e fim pelas posições que chegam. A distância e o traçado saem do PostGIS. A velocidade máxima vem de uma janela de três leituras, pra um pico isolado de GPS não virar recorde. Deslocamento com menos de 500 m ou abaixo de 24 km/h não conta.

### Foto

A foto é recortada e reduzida no aparelho antes de subir. O servidor confere o tipo pelo conteúdo, recodifica em duas versões pequenas e joga o original fora, sem metadado nenhum: foto de celular costuma carregar no EXIF a coordenada de onde foi tirada.

## Rodando local

Precisa de Erlang, Elixir, bun e Node (versões no `.tool-versions`), Docker, JDK 21 e o Android SDK.

```sh
scripts/setup.sh
```

Isso liga os hooks do git, sobe o Postgres com PostGIS (só em `127.0.0.1`) e instala as dependências. Depois:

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

O endereço do servidor entra na montagem (`PUBLIC_API_URL`); sem ele o app aponta para o servidor publicado. No app, **Criar um grupo**. Sem TLS só funciona no build de depuração.

A tela **Diagnóstico** mostra o estado da coleta, a fila, quantas vezes o GPS ligou e, no build de depuração, simula eventos de atividade.

Testes:

```sh
cd backend && mix precommit                              # compila, formata, credo, testes
cd frontend && bun run check && bun test                 # biome, tipos, testes
cd frontend/android && ./gradlew testDebugUnitTest       # máquina de estados
```

## Publicar

O servidor roda no Render, em Docker, com o banco no Neon, tudo em plano gratuito, como no TrackRide. O passo a passo e as variáveis estão em [docs/DEPLOY.md](docs/DEPLOY.md). O plano gratuito dorme sem uso; o app avisa "Ligando o servidor" e tenta de novo sozinho.

O APK de release é montado e assinado no GitHub Actions a cada push na `main` e fica na release [`apk-latest`](https://github.com/br1ansouza/farol/releases/tag/apk-latest). Depois de instalado uma vez, o próprio app procura e instala as versões seguintes.

## O que ainda falta

- Medir a bateria em um dia de uso num aparelho de entrada. Sem esse número a parte de localização não está concluída.
- Tiles do mapa próprios. Hoje vêm do OpenFreeMap, que enxerga quais regiões são baixadas.
