defmodule FarolWeb.PercursoController do
  use FarolWeb, :controller

  alias Farol.Percursos
  alias FarolWeb.PercursoJSON

  action_fallback FarolWeb.FallbackController

  # Com `de` e `ate`: todos os percursos do grupo que começaram no período, para o
  # resumo da semana. Sem eles: os mais recentes, para o cartão de cada aparelho.
  def index(conn, %{"de" => de, "ate" => ate}) do
    with {:ok, de, _} <- DateTime.from_iso8601(de),
         {:ok, ate, _} <- DateTime.from_iso8601(ate),
         true <- DateTime.compare(de, ate) == :lt do
      listar(conn, &Percursos.do_grupo(&1, de, ate))
    else
      _ -> {:error, :invalido}
    end
  end

  def index(conn, _params), do: listar(conn, &Percursos.listar/1)

  defp listar(conn, buscar) do
    aparelho = conn.assigns.aparelho
    # Quem parou e ficou em silêncio tem o percurso fechado agora, antes de listar.
    Percursos.conferir_do_grupo(aparelho)

    percursos =
      for {percurso, nome} <- buscar.(aparelho) do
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
