defmodule FarolWeb.Router do
  use FarolWeb, :router

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/api", FarolWeb do
    pipe_through :api

    get "/saude", SaudeController, :show
  end

  scope "/api", FarolWeb do
    pipe_through [:api, FarolWeb.Plugs.TokenDeDesenvolvimento]

    post "/posicoes", PosicaoController, :create
  end
end
