defmodule FarolWeb.Router do
  use FarolWeb, :router

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/api", FarolWeb do
    pipe_through :api

    get "/saude", SaudeController, :show
  end

  # Sem credencial: quem entra apresenta o segredo de instalação ou a chave do grupo.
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
    put "/perfil/foto", PerfilController, :trocar_foto
    delete "/perfil/foto", PerfilController, :remover_foto
    get "/lugares", LugarController, :index
    post "/lugares", LugarController, :create
    put "/lugares/:id", LugarController, :update
    delete "/lugares/:id", LugarController, :delete
    get "/aparelhos/:id/historico", HistoricoController, :show
    get "/percursos", PercursoController, :index
    get "/percursos/:id/tracado", PercursoController, :tracado
    post "/socket", SocketController, :create
    get "/eventos", EventoController, :index
    post "/posicoes", PosicaoController, :create
  end
end
