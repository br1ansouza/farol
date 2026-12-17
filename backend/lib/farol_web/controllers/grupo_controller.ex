defmodule FarolWeb.GrupoController do
  use FarolWeb, :controller

  alias Farol.Acesso
  alias FarolWeb.GrupoJSON

  action_fallback FarolWeb.FallbackController

  def create(conn, %{"nome" => nome, "aparelho" => aparelho}) do
    with {:ok, criado} <- Acesso.criar_grupo(nome, aparelho, conn.remote_ip) do
      conn
      |> put_status(:created)
      |> put_resp_header("cache-control", "no-store")
      |> json(Map.put(GrupoJSON.entrada(criado), :chave, criado.chave))
    end
  end

  def create(_conn, _params), do: {:error, :invalido}

  def show(conn, _params) do
    aparelho = conn.assigns.aparelho
    json(conn, GrupoJSON.grupo(Acesso.grupo_de(aparelho), aparelho.id))
  end

  def trancar(conn, _params) do
    with :ok <- Acesso.trancar(conn.assigns.aparelho), do: show(conn, %{})
  end

  def destrancar(conn, _params) do
    with :ok <- Acesso.destrancar(conn.assigns.aparelho), do: show(conn, %{})
  end

  def trocar_chave(conn, _params) do
    with {:ok, chave} <- Acesso.trocar_chave(conn.assigns.aparelho),
         do: json(conn, %{chave: chave})
  end
end
