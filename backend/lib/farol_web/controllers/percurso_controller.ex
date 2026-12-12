defmodule FarolWeb.PercursoController do
  use FarolWeb, :controller

  alias Farol.Percursos
  alias FarolWeb.PercursoJSON

  action_fallback FarolWeb.FallbackController

  def index(conn, _params) do
    percursos =
      for {percurso, nome} <- Percursos.listar(conn.assigns.aparelho) do
        percurso
        |> PercursoJSON.resumo()
        |> Map.merge(%{aparelho_id: percurso.aparelho_id, aparelho: nome})
      end

    json(conn, %{percursos: percursos})
  end

  def tracado(conn, %{"id" => id}) do
    with {:ok, pontos} <- Percursos.tracado(conn.assigns.aparelho, id) do
      json(conn, %{pontos: pontos})
    end
  end
end
