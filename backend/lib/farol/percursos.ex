defmodule Farol.Percursos do
  @moduledoc """
  Detecta sozinho o início e o fim de cada percurso a partir das posições que
  chegam, e guarda o resumo: duração, distância, velocidade média e máxima e o
  traçado simplificado.

  O estado vive no banco, não em memória: reiniciar o servidor no meio de um
  percurso não perde nada.
  """

  import Ecto.Query

  alias Farol.Acesso.Aparelho
  alias Farol.Lugares
  alias Farol.Percursos.Percurso
  alias Farol.Repo

  # Abaixo disso não é percurso: é manobra, ida a pé ou ruído de GPS.
  @distancia_minima_m 500
  # ~24 km/h, o limiar que o Life360 usa.
  @velocidade_minima_ms 6.7
  # Sem posição por esse tempo, o percurso é dado por encerrado onde parou.
  @silencio_maximo_s 10 * 60
  # Tolerância da simplificação do traçado, em graus (~10 m).
  @tolerancia_do_tracado 0.0001
  # Leitura pior que isso não entra em distância nem em velocidade.
  @precisao_maxima_m 50

  @doc """
  Recebe as posições aceitas de um lote, em qualquer ordem, e abre, estende ou
  fecha o percurso do aparelho. Devolve os percursos concluídos por este lote.
  """
  def acompanhar(_aparelho_id, []), do: []

  def acompanhar(aparelho_id, posicoes) do
    {:ok, concluidos} =
      Repo.transaction(fn ->
        # Trava o aparelho: dois lotes do mesmo aparelho não disputam o mesmo percurso.
        aparelho = Repo.one!(from a in Aparelho, where: a.id == ^aparelho_id, lock: "FOR UPDATE")

        aberto =
          Repo.one(from p in Percurso, where: p.aparelho_id == ^aparelho_id and is_nil(p.fim_em))

        {aberto, concluidos} =
          posicoes
          |> Enum.sort_by(& &1.registrada_em, DateTime)
          |> Enum.reduce({aberto, []}, &passo(aparelho, &1, &2))

        _ = aberto
        Enum.reverse(concluidos)
      end)

    concluidos
  end

  def listar(%Aparelho{grupo_id: grupo_id}, limite \\ 50) do
    Repo.all(
      from p in Percurso,
        join: a in assoc(p, :aparelho),
        where: p.grupo_id == ^grupo_id and not is_nil(p.fim_em),
        order_by: [desc: p.inicio_em],
        limit: ^limite,
        select: {p, a.nome}
    )
  end

  @doc "Percursos concluídos de um aparelho do mesmo grupo dentro de um intervalo."
  def do_aparelho(%Aparelho{grupo_id: grupo_id}, aparelho_id, de, ate) do
    Repo.all(
      from p in Percurso,
        where: p.grupo_id == ^grupo_id and p.aparelho_id == ^aparelho_id and not is_nil(p.fim_em),
        where: p.inicio_em < ^ate and p.fim_em >= ^de,
        order_by: p.inicio_em
    )
  end

  @doc "Traçado de um percurso do mesmo grupo, como lista de [lon, lat]. Outro grupo responde como inexistente."
  def tracado(%Aparelho{grupo_id: grupo_id}, id) do
    with {:ok, id} <- Ecto.UUID.cast(id),
         %{rows: [[geojson]]} when is_binary(geojson) <-
           Repo.query!(
             "SELECT ST_AsGeoJSON(tracado, 5) FROM percursos WHERE id = $1 AND grupo_id = $2 AND fim_em IS NOT NULL",
             [Ecto.UUID.dump!(id), Ecto.UUID.dump!(grupo_id)]
           ) do
      {:ok, Jason.decode!(geojson)["coordinates"]}
    else
      _ -> {:error, :nao_encontrado}
    end
  end

  # Posição antiga, de antes do que o percurso aberto já viu (lote atrasado): ignora.
  defp passo(
         _aparelho,
         %{registrada_em: em},
         {%Percurso{ultima_posicao_em: ultima} = aberto, concluidos}
       )
       when not is_nil(ultima) and em <= ultima,
       do: {aberto, concluidos}

  defp passo(aparelho, %{estado: "em_veiculo"} = posicao, {nil, concluidos}) do
    {abrir(aparelho, posicao), concluidos}
  end

  defp passo(aparelho, %{estado: "em_veiculo"} = posicao, {%Percurso{} = aberto, concluidos}) do
    if DateTime.diff(posicao.registrada_em, aberto.ultima_posicao_em) > @silencio_maximo_s do
      # Ficou tempo demais sem notícia: o percurso anterior terminou onde parou; este é outro.
      concluidos = juntar(fechar(aberto), concluidos)
      {abrir(aparelho, posicao), concluidos}
    else
      {estender(aberto, posicao), concluidos}
    end
  end

  # Parado ou andando com percurso aberto: o percurso acabou na última posição em veículo.
  defp passo(_aparelho, _posicao, {%Percurso{} = aberto, concluidos}) do
    {nil, juntar(fechar(aberto), concluidos)}
  end

  defp passo(_aparelho, _posicao, {nil, concluidos}), do: {nil, concluidos}

  defp juntar(nil, concluidos), do: concluidos
  defp juntar(percurso, concluidos), do: [percurso | concluidos]

  defp abrir(aparelho, posicao) do
    lugar = Lugares.em(aparelho.grupo_id, posicao.lat, posicao.lon)

    Repo.insert!(%Percurso{
      aparelho_id: aparelho.id,
      grupo_id: aparelho.grupo_id,
      inicio_em: posicao.registrada_em,
      ultima_posicao_em: posicao.registrada_em,
      origem: lugar && lugar.nome
    })
  end

  defp estender(aberto, posicao) do
    aberto |> Ecto.Changeset.change(ultima_posicao_em: posicao.registrada_em) |> Repo.update!()
  end

  # Fecha com os números calculados no banco. Devolve nil se não chegou a ser um percurso.
  defp fechar(%Percurso{} = aberto) do
    %{rows: [[distancia, maxima, fim_lon, fim_lat]]} =
      Repo.query!(
        """
        WITH pontos AS (
          SELECT ponto::geometry AS g, registrada_em, velocidade_ms,
                 -- Máxima em janela de três leituras: um pico isolado de GPS não vira recorde.
                 avg(velocidade_ms) OVER (ORDER BY registrada_em ROWS BETWEEN 1 PRECEDING AND 1 FOLLOWING) AS suavizada,
                 count(velocidade_ms) OVER (ORDER BY registrada_em ROWS BETWEEN 1 PRECEDING AND 1 FOLLOWING) AS leituras
          FROM posicoes
          WHERE aparelho_id = $1 AND estado = 'em_veiculo' AND precisao_m <= $4
            AND registrada_em BETWEEN $2 AND $3
        ), linha AS (
          SELECT ST_MakeLine(g ORDER BY registrada_em) AS g FROM pontos
        )
        SELECT coalesce(ST_Length(linha.g::geography), 0),
               (SELECT max(suavizada) FROM pontos WHERE leituras = 3),
               ST_X(ST_EndPoint(linha.g)), ST_Y(ST_EndPoint(linha.g))
        FROM linha
        """,
        [
          Ecto.UUID.dump!(aberto.aparelho_id),
          aberto.inicio_em,
          aberto.ultima_posicao_em,
          @precisao_maxima_m
        ]
      )

    duracao = DateTime.diff(aberto.ultima_posicao_em, aberto.inicio_em)

    if distancia >= @distancia_minima_m and (maxima || 0) >= @velocidade_minima_ms and duracao > 0 do
      destino = fim_lat && Lugares.em(aberto.grupo_id, fim_lat, fim_lon)

      Repo.query!(
        """
        UPDATE percursos SET tracado = (
          SELECT ST_Simplify(ST_MakeLine(ponto::geometry ORDER BY registrada_em), $5)
          FROM posicoes
          WHERE aparelho_id = $1 AND estado = 'em_veiculo' AND precisao_m <= $4
            AND registrada_em BETWEEN $2 AND $3
        ) WHERE id = $6
        """,
        [
          Ecto.UUID.dump!(aberto.aparelho_id),
          aberto.inicio_em,
          aberto.ultima_posicao_em,
          @precisao_maxima_m,
          @tolerancia_do_tracado,
          Ecto.UUID.dump!(aberto.id)
        ]
      )

      aberto
      |> Ecto.Changeset.change(
        fim_em: aberto.ultima_posicao_em,
        destino: destino && destino.nome,
        distancia_m: distancia,
        duracao_s: duracao,
        velocidade_media_ms: distancia / duracao,
        velocidade_maxima_ms: maxima
      )
      |> Repo.update!()
    else
      Repo.delete!(aberto)
      nil
    end
  end
end
