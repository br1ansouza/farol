defmodule Farol.Percursos do
  @moduledoc """
  Detecta sozinho o início e o fim de cada percurso a partir das posições que
  chegam, de veículo ou a pé, e guarda o resumo: duração, distância, tempo
  parado, velocidade média e máxima e o traçado simplificado.

  O estado vive no banco, não em memória: reiniciar o servidor no meio de um
  percurso não perde nada.
  """

  import Ecto.Query

  alias Farol.Acesso.Aparelho
  alias Farol.Lugares
  alias Farol.Percursos.Percurso
  alias Farol.Repo

  # Abaixo disso não é percurso: é manobra, ida até o carro ou ruído de GPS.
  @distancia_minima_m 500
  # ~24 km/h, o limiar que o Life360 usa.
  @velocidade_minima_ms 6.7
  # A pé a leitura vem da rede, mais espaçada e menos precisa: o mínimo é em
  # distância e em tempo, e a média separa caminhada e corrida de veículo.
  @distancia_minima_a_pe_m 400
  @duracao_minima_a_pe_s 4 * 60
  @media_maxima_a_pe_ms 3.5
  # Sem posição por esse tempo, o percurso é dado por encerrado onde parou. A pé
  # as leituras chegam com minutos de intervalo.
  @silencio_maximo_s %{"veiculo" => 10 * 60, "a_pe" => 20 * 60}
  # Tolerância da simplificação do traçado, em graus (~10 m).
  @tolerancia_do_tracado 0.0001
  # Leitura pior que isso não entra em distância nem em velocidade.
  @precisao_maxima_m %{"veiculo" => 50, "a_pe" => 100}
  # Trecho mais lento que isso entre duas leituras conta como tempo parado.
  @velocidade_parado_ms 0.5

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

  # Parado: o percurso aberto acabou na última posição em movimento.
  defp passo(_aparelho, %{estado: "parado"}, {nil, concluidos}), do: {nil, concluidos}

  defp passo(_aparelho, %{estado: "parado"}, {%Percurso{} = aberto, concluidos}),
    do: {nil, juntar(fechar(aberto), concluidos)}

  defp passo(aparelho, posicao, {nil, concluidos}), do: {abrir(aparelho, posicao), concluidos}

  defp passo(aparelho, posicao, {%Percurso{} = aberto, concluidos}) do
    modo = modo_de(posicao)

    cond do
      # Ficou tempo demais sem notícia: o percurso anterior terminou onde parou; este é outro.
      DateTime.diff(posicao.registrada_em, aberto.ultima_posicao_em) >
          @silencio_maximo_s[aberto.modo] ->
        trocar(aparelho, aberto, posicao, concluidos)

      modo == aberto.modo ->
        {estender(aberto, posicao), concluidos}

      # Desceu do veículo e saiu andando: o percurso de veículo acabou; a caminhada é outro.
      modo == "a_pe" ->
        trocar(aparelho, aberto, posicao, concluidos)

      # Estava a pé e entrou em um veículo.
      true ->
        embarcar(aparelho, aberto, posicao, concluidos)
    end
  end

  # Percurso de veículo sempre começa com o aparelho "andando": é como ele sai da
  # cerca, até a velocidade mostrar que é veículo. Se o trecho a pé foi uma
  # caminhada de verdade, ela fica guardada e o veículo é outro percurso. Se
  # não, era só o começo do percurso de veículo, que passa a contar desde ali.
  defp embarcar(aparelho, aberto, posicao, concluidos) do
    if caminhada?(resumir(aberto)) do
      trocar(aparelho, aberto, posicao, concluidos)
    else
      aberto =
        aberto
        |> Ecto.Changeset.change(modo: "veiculo", ultima_posicao_em: posicao.registrada_em)
        |> Repo.update!()

      {aberto, concluidos}
    end
  end

  # Fecha antes de abrir: só pode haver um percurso em andamento por aparelho.
  defp trocar(aparelho, aberto, posicao, concluidos) do
    concluidos = juntar(fechar(aberto), concluidos)
    {abrir(aparelho, posicao), concluidos}
  end

  defp modo_de(%{estado: "em_veiculo"}), do: "veiculo"
  defp modo_de(%{estado: "andando"}), do: "a_pe"

  defp juntar(nil, concluidos), do: concluidos
  defp juntar(percurso, concluidos), do: [percurso | concluidos]

  defp abrir(aparelho, posicao) do
    lugar = Lugares.em(aparelho.grupo_id, posicao.lat, posicao.lon)

    Repo.insert!(%Percurso{
      aparelho_id: aparelho.id,
      grupo_id: aparelho.grupo_id,
      modo: modo_de(posicao),
      inicio_em: posicao.registrada_em,
      ultima_posicao_em: posicao.registrada_em,
      origem: lugar && lugar.nome
    })
  end

  defp estender(aberto, posicao) do
    aberto |> Ecto.Changeset.change(ultima_posicao_em: posicao.registrada_em) |> Repo.update!()
  end

  # Os números do percurso, calculados no banco sobre as posições em movimento.
  defp resumir(%Percurso{} = aberto) do
    %{rows: [[distancia, maxima, parado, fim_lon, fim_lat]]} =
      Repo.query!(
        """
        WITH pontos AS (
          SELECT ponto::geometry AS g, registrada_em, velocidade_ms,
                 -- Máxima em janela de três leituras: um pico isolado de GPS não vira recorde.
                 avg(velocidade_ms) OVER (ORDER BY registrada_em ROWS BETWEEN 1 PRECEDING AND 1 FOLLOWING) AS suavizada,
                 count(velocidade_ms) OVER (ORDER BY registrada_em ROWS BETWEEN 1 PRECEDING AND 1 FOLLOWING) AS leituras,
                 ST_Distance(ponto, lag(ponto) OVER (ORDER BY registrada_em)) AS metros,
                 extract(epoch FROM registrada_em - lag(registrada_em) OVER (ORDER BY registrada_em)) AS segundos
          FROM posicoes
          WHERE aparelho_id = $1 AND estado <> 'parado' AND precisao_m <= $4
            AND registrada_em BETWEEN $2 AND $3
        ), linha AS (
          SELECT ST_MakeLine(g ORDER BY registrada_em) AS g FROM pontos
        )
        SELECT coalesce(ST_Length(linha.g::geography), 0),
               (SELECT max(suavizada) FROM pontos WHERE leituras = 3),
               (SELECT coalesce(sum(segundos), 0) FROM pontos WHERE segundos > 0 AND metros / segundos < $5),
               ST_X(ST_EndPoint(linha.g)), ST_Y(ST_EndPoint(linha.g))
        FROM linha
        """,
        [
          Ecto.UUID.dump!(aberto.aparelho_id),
          aberto.inicio_em,
          aberto.ultima_posicao_em,
          @precisao_maxima_m[aberto.modo],
          @velocidade_parado_ms
        ]
      )

    duracao = DateTime.diff(aberto.ultima_posicao_em, aberto.inicio_em)

    %{
      distancia: distancia,
      maxima: maxima,
      parado: parado |> Decimal.new() |> Decimal.round() |> Decimal.to_integer(),
      duracao: duracao,
      media: if(duracao > 0, do: distancia / duracao, else: 0.0),
      fim: fim_lat && {fim_lat, fim_lon}
    }
  end

  defp caminhada?(%{distancia: distancia, duracao: duracao, media: media}) do
    distancia >= @distancia_minima_a_pe_m and duracao >= @duracao_minima_a_pe_s and
      media <= @media_maxima_a_pe_ms
  end

  # O que o percurso foi, pelos números: o modo com que ele entra no histórico,
  # ou nil se não chegou a ser um percurso.
  defp classificar(%Percurso{modo: "veiculo"}, resumo) do
    if resumo.distancia >= @distancia_minima_m and
         (resumo.maxima || 0) >= @velocidade_minima_ms and resumo.duracao > 0,
       do: "veiculo"
  end

  defp classificar(%Percurso{modo: "a_pe"}, resumo) do
    cond do
      caminhada?(resumo) ->
        "a_pe"

      # Rápido demais para ser a pé: um veículo que o aparelho não reconheceu.
      resumo.distancia >= @distancia_minima_m and resumo.media > @media_maxima_a_pe_ms ->
        "veiculo"

      true ->
        nil
    end
  end

  # Fecha com os números calculados no banco. Devolve nil se não chegou a ser um percurso.
  defp fechar(%Percurso{} = aberto) do
    resumo = resumir(aberto)

    case classificar(aberto, resumo) do
      nil ->
        Repo.delete!(aberto)
        nil

      modo ->
        destino =
          with {lat, lon} <- resumo.fim, do: Lugares.em(aberto.grupo_id, lat, lon)

        Repo.query!(
          """
          UPDATE percursos SET tracado = (
            SELECT ST_Simplify(ST_MakeLine(ponto::geometry ORDER BY registrada_em), $5)
            FROM posicoes
            WHERE aparelho_id = $1 AND estado <> 'parado' AND precisao_m <= $4
              AND registrada_em BETWEEN $2 AND $3
          ) WHERE id = $6
          """,
          [
            Ecto.UUID.dump!(aberto.aparelho_id),
            aberto.inicio_em,
            aberto.ultima_posicao_em,
            @precisao_maxima_m[aberto.modo],
            @tolerancia_do_tracado,
            Ecto.UUID.dump!(aberto.id)
          ]
        )

        aberto
        |> Ecto.Changeset.change(
          modo: modo,
          fim_em: aberto.ultima_posicao_em,
          destino: destino && destino.nome,
          distancia_m: resumo.distancia,
          duracao_s: resumo.duracao,
          parado_s: resumo.parado,
          velocidade_media_ms: resumo.media,
          velocidade_maxima_ms: resumo.maxima
        )
        |> Repo.update!()
    end
  end
end
