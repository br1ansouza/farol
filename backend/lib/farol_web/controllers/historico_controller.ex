defmodule FarolWeb.HistoricoController do
  use FarolWeb, :controller

  alias Farol.Localizacao.{Historico, Limpeza}
  alias Farol.Percursos
  alias FarolWeb.PercursoJSON

  action_fallback FarolWeb.FallbackController

  def show(conn, %{"id" => id, "de" => de, "ate" => ate}) do
    aparelho = conn.assigns.aparelho

    with {:ok, de, _} <- DateTime.from_iso8601(de),
         {:ok, ate, _} <- DateTime.from_iso8601(ate),
         {:ok, pontos} <- Historico.trajeto(aparelho, id, de, ate) do
      # Quem parou e ficou em silêncio tem o percurso fechado agora, antes de listar.
      Percursos.conferir_do_grupo(aparelho)

      # Cada percurso leva o próprio traçado: o app mostra um por vez sem buscar de novo.
      percursos =
        for {percurso, tracado} <- Percursos.do_aparelho(aparelho, id, de, ate) do
          percurso
          |> PercursoJSON.resumo()
          |> Map.merge(%{em_andamento: is_nil(percurso.fim_em), pontos: tracado})
        end

      json(conn, %{pontos: pontos, percursos: percursos, dias: Limpeza.dias()})
    else
      {:error, motivo} when motivo in [:nao_encontrado, :invalido] -> {:error, motivo}
      _ -> {:error, :invalido}
    end
  end

  def show(_conn, _params), do: {:error, :invalido}
end
