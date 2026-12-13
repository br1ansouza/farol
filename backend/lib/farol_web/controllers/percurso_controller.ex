defmodule FarolWeb.PercursoController do
  use FarolWeb, :controller

  alias Farol.Percursos
  alias FarolWeb.PercursoJSON

  action_fallback FarolWeb.FallbackController

  def index(conn, _params) do
    aparelho = conn.assigns.aparelho
    # Quem parou e ficou em silêncio tem o percurso fechado agora, antes de listar.
    Percursos.conferir_do_grupo(aparelho)

    percursos =
      for {percurso, nome} <- Percursos.listar(aparelho) do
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
