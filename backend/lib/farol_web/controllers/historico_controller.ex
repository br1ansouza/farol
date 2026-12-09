defmodule FarolWeb.HistoricoController do
  use FarolWeb, :controller

  alias Farol.Localizacao.{Historico, Limpeza}
  alias Farol.Percursos

  action_fallback FarolWeb.FallbackController

  def show(conn, %{"id" => id, "de" => de, "ate" => ate}) do
    aparelho = conn.assigns.aparelho

    with {:ok, de, _} <- DateTime.from_iso8601(de),
         {:ok, ate, _} <- DateTime.from_iso8601(ate),
         {:ok, pontos} <- Historico.trajeto(aparelho, id, de, ate) do
      percursos =
        for p <- Percursos.do_aparelho(aparelho, id, de, ate) do
          %{
            id: p.id,
            inicio_em: p.inicio_em,
            fim_em: p.fim_em,
            origem: p.origem,
            destino: p.destino,
            duracao_s: p.duracao_s,
            distancia_m: p.distancia_m,
            velocidade_media_ms: p.velocidade_media_ms,
            velocidade_maxima_ms: p.velocidade_maxima_ms,
            modo: p.modo,
            parado_s: p.parado_s
          }
        end

      json(conn, %{pontos: pontos, percursos: percursos, dias: Limpeza.dias()})
    else
      {:error, motivo} when motivo in [:nao_encontrado, :invalido] -> {:error, motivo}
      _ -> {:error, :invalido}
    end
  end

  def show(_conn, _params), do: {:error, :invalido}
end
