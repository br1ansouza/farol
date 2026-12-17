import Config

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :farol, Farol.Repo,
  username: System.get_env("POSTGRES_USER", "farol"),
  password: System.get_env("POSTGRES_PASSWORD", "farol"),
  hostname: System.get_env("POSTGRES_HOST", "127.0.0.1"),
  port: String.to_integer(System.get_env("POSTGRES_PORT", "5432")),
  database: "farol_test#{System.get_env("MIX_TEST_PARTITION")}",
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: System.schedulers_online() * 2

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :farol, FarolWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "ScoSqJIBUffGSUzKy9mKhlid0uMg5S/rwQkNcbbk/h6DV4aU49jA++WMc8A/fq4p",
  server: false

config :farol, limpeza_automatica: false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true

# Nos testes o fluxo de recados dura pouco, para a resposta terminar sozinha.
config :farol, fluxo_de_recados: [duracao_ms: 1_500, pulso_ms: 100]

# Os testes criam grupos o tempo todo; a cota real é testada à parte.
config :farol, grupos_por_dia: [por_origem: 100_000, no_servidor: 100_000]

# Os testes mandam centenas de lotes num instante; a cota real é testada à parte.
config :farol, cota_de_posicoes: [lotes_por_minuto: 1_000_000, por_dia: 100_000_000]
