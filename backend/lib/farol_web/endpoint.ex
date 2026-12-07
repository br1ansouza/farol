defmodule FarolWeb.Endpoint do
  use Phoenix.Endpoint, otp_app: :farol

  # Tempo real para quem está com o app aberto. Só WebSocket; a origem aceita é
  # a da WebView do app.
  socket "/socket", FarolWeb.AparelhoSocket,
    websocket: [max_frame_size: 16_000, timeout: 45_000],
    longpoll: false

  # Teto do corpo de qualquer requisição JSON. Rotas que precisarem de mais
  # (foto do perfil) definem o próprio limite.
  @limite_corpo 256_000

  # Code reloading can be explicitly enabled under the
  # :code_reloader configuration of your endpoint.
  if code_reloading? do
    plug Phoenix.CodeReloader
    plug Phoenix.Ecto.CheckRepoStatus, otp_app: :farol
  end

  # Atrás de um proxy confiável, o IP de quem chama vem do cabeçalho; sem isso o
  # limite de tentativas por IP contaria o proxy inteiro como uma pessoa só.
  plug Plug.RewriteOn, {__MODULE__, :cabecalhos_do_proxy, []}

  plug Plug.RequestId
  plug Plug.Telemetry, event_prefix: [:phoenix, :endpoint]

  plug Plug.Parsers,
    parsers: [:json],
    pass: ["application/json"],
    length: @limite_corpo,
    body_reader: {FarolWeb.CorpoBruto, :ler, []},
    json_decoder: Phoenix.json_library()

  plug Plug.Head
  plug FarolWeb.Router

  @doc false
  def cabecalhos_do_proxy do
    if Application.get_env(:farol, :proxy_confiavel, false), do: [:x_forwarded_for], else: []
  end
end
