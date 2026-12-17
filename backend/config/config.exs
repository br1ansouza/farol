# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :farol,
  ecto_repos: [Farol.Repo],
  generators: [timestamp_type: :utc_datetime, binary_id: true]

# Configure the endpoint
config :farol, FarolWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [json: FarolWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: Farol.PubSub,
  # Origem da WebView do Capacitor no Android.
  check_origin: ["https://localhost"]

# Configure Elixir's Logger
config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Criar grupo não pede segredo: o que segura o abuso é a cota por dia, por origem
# (IP, ou /64 em IPv6) e no servidor inteiro.
config :farol, grupos_por_dia: [por_origem: 3, no_servidor: 30]

# Quanto um aparelho pode mandar. O app guarda até 20 mil posições sem rede e
# sobe em lotes de 500, 40 lotes seguidos; lendo a cada 3 s o dia inteiro, gera
# menos de 29 mil. Acima disto não é o app.
config :farol, cota_de_posicoes: [lotes_por_minuto: 120, por_dia: 40_000]

# O app que abre os links de convite: pacote e impressão digital (SHA-256) do
# certificado que assina o APK de release. A impressão é pública: sai no log do
# workflow do APK e em qualquer APK instalado.
config :farol, :app_android,
  pacote: "dev.br1ansouza.farol",
  certificados: [
    "6C:15:34:5D:F2:EC:DA:EA:50:AB:50:A1:84:39:67:7E:0D:02:CA:53:7A:0B:FC:24:E1:68:54:2C:69:D0:35:20"
  ]

# Conexão que avisa o aparelho na hora em que chega recado. O pulso fica abaixo
# dos 100 s em que o proxy corta conexão parada; a duração, abaixo dos 15 minutos
# sem requisição nova em que a hospedagem gratuita põe o servidor para dormir.
config :farol, fluxo_de_recados: [duracao_ms: 14 * 60_000, pulso_ms: 50_000]

# Coordenada e credencial nunca aparecem no log de parâmetros.
config :phoenix, :filter_parameters, [
  "posicoes",
  "lat",
  "lon",
  "chave",
  "assinatura",
  "foto",
  "token",
  "texto"
]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
