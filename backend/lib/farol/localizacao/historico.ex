defmodule Farol.Localizacao.Historico do
  @moduledoc """
  Linha do tempo de um aparelho: por onde ele passou em um intervalo de até um dia.
  """

  alias Farol.Acesso.Aparelho
  alias Farol.Repo

  @intervalo_maximo_s 26 * 3600
  # Tolerância da simplificação, em graus (~10 m).
  @tolerancia 0.0001

  @doc """
  Trajeto simplificado de um aparelho do mesmo grupo entre `de` e `ate`, como
  lista de [lon, lat]. Aparelho de outro grupo responde como inexistente.
  """
  def trajeto(%Aparelho{grupo_id: grupo_id}, aparelho_id, de, ate) do
    with {:ok, aparelho_id} <- Ecto.UUID.cast(aparelho_id),
         true <-
           DateTime.compare(de, ate) == :lt and DateTime.diff(ate, de) <= @intervalo_maximo_s,
         %Aparelho{grupo_id: ^grupo_id} <- Repo.get(Aparelho, aparelho_id) do
      %{rows: [[geojson]]} =
        Repo.query!(
          """
          SELECT ST_AsGeoJSON(ST_Simplify(ST_MakeLine(ponto::geometry ORDER BY registrada_em), $4), 5)
          FROM posicoes
          WHERE aparelho_id = $1 AND registrada_em >= $2 AND registrada_em < $3 AND precisao_m <= 100
          """,
          [Ecto.UUID.dump!(aparelho_id), de, ate, @tolerancia]
        )

      {:ok, pontos(geojson)}
    else
      false -> {:error, :invalido}
      _ -> {:error, :nao_encontrado}
    end
  end

  defp pontos(nil), do: []

  defp pontos(geojson) do
    case Jason.decode!(geojson) do
      %{"type" => "LineString", "coordinates" => coordenadas} -> coordenadas
      %{"type" => "Point", "coordinates" => coordenada} -> [coordenada]
      _ -> []
    end
  end
end
