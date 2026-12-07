defmodule FarolWeb.Router do
  use FarolWeb, :router

  pipeline :api do
    plug :accepts, ["json"]
    plug :cabecalhos_de_seguranca
  end

  # Nada daqui é página: o navegador não deve adivinhar tipo, enquadrar nem repassar a origem.
  defp cabecalhos_de_seguranca(conn, _opcoes) do
    conn
    |> put_resp_header("x-content-type-options", "nosniff")
    |> put_resp_header("x-frame-options", "DENY")
    |> put_resp_header("referrer-policy", "no-referrer")
    |> put_resp_header("content-security-policy", "default-src 'none'; frame-ancestors 'none'")
  end

  # Link do convite: a única página do servidor, que define os próprios cabeçalhos,
  # e o arquivo que diz ao Android que esse link pertence ao app.
  scope "/", FarolWeb do
    get "/entrar", ConviteController, :show
    get "/.well-known/assetlinks.json", ConviteController, :vinculos
  end

  scope "/api", FarolWeb do
    pipe_through :api

    get "/saude", SaudeController, :show
  end

  # Sem credencial: criar grupo tem cota por dia; entrar exige a chave do grupo.
  scope "/api", FarolWeb do
    pipe_through :api

    post "/grupos", GrupoController, :create
    post "/entrar", EntradaController, :create
  end

  scope "/api", FarolWeb do
    pipe_through [:api, FarolWeb.Plugs.AparelhoAutenticado]

    get "/grupo", GrupoController, :show
    post "/grupo/trancar", GrupoController, :trancar
    post "/grupo/destrancar", GrupoController, :destrancar
    post "/grupo/chave", GrupoController, :trocar_chave
    delete "/aparelhos/:id", AparelhoController, :delete
    get "/aparelhos/:id/foto/:tamanho", PerfilController, :foto
    put "/perfil", PerfilController, :renomear
    put "/perfil/compartilhamento", PerfilController, :compartilhamento
    put "/perfil/foto", PerfilController, :trocar_foto
    delete "/perfil/foto", PerfilController, :remover_foto
    get "/lugares", LugarController, :index
    post "/lugares", LugarController, :create
    put "/lugares/:id", LugarController, :update
    delete "/lugares/:id", LugarController, :delete
    get "/aparelhos/:id/historico", HistoricoController, :show
    get "/percursos", PercursoController, :index
    get "/percursos/:id/tracado", PercursoController, :tracado
    post "/mensagens", MensagemController, :create
    get "/mensagens/pendentes", MensagemController, :pendentes
    get "/mensagens/fluxo", MensagemController, :fluxo
    post "/socket", SocketController, :create
    get "/eventos", EventoController, :index
    post "/posicoes", PosicaoController, :create
  end
end
