defmodule FarolWeb.LugarController do
  use FarolWeb, :controller

  alias Farol.Lugares

  action_fallback FarolWeb.FallbackController

  def index(conn, _params) do
    json(conn, %{lugares: Enum.map(Lugares.listar(conn.assigns.aparelho), &lugar/1)})
  end

  def create(conn, params) do
    with {:ok, criado} <- Lugares.criar(conn.assigns.aparelho, params) do
      conn |> put_status(:created) |> json(lugar(criado))
    end
  end

  def update(conn, %{"id" => id} = params) do
    with {:ok, atualizado} <- Lugares.atualizar(conn.assigns.aparelho, id, params) do
      json(conn, lugar(atualizado))
    end
  end

  def delete(conn, %{"id" => id}) do
    with :ok <- Lugares.remover(conn.assigns.aparelho, id) do
      send_resp(conn, :no_content, "")
    end
  end

  defp lugar(l), do: %{id: l.id, nome: l.nome, lat: l.lat, lon: l.lon, raio_m: l.raio_m}
end
