defmodule FarolWeb.EntradaController do
  use FarolWeb, :controller

  alias Farol.Acesso
  alias FarolWeb.GrupoJSON

  action_fallback FarolWeb.FallbackController

  def create(conn, %{"chave" => chave, "aparelho" => aparelho}) do
    with {:ok, entrada} <- Acesso.entrar(chave, aparelho, conn.remote_ip) do
      conn
      |> put_status(:created)
      |> put_resp_header("cache-control", "no-store")
      |> json(GrupoJSON.entrada(entrada))
    end
  end

  def create(_conn, _params), do: {:error, :recusado}
end
