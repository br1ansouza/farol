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
