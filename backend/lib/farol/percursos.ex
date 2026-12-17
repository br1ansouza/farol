defmodule Farol.Percursos do
  @moduledoc """
  Os percursos de cada aparelho: de uma parada até a próxima, de veículo ou a
  pé, com duração, distância, tempo parado, velocidade média e máxima e o
  traçado simplificado.

  Quem diz o que é percurso é `Farol.Percursos.Segmentacao`, a partir das
  posições guardadas. Aqui o resultado é gravado para a leitura ser barata. O
  que já foi gravado não é mexido, com uma exceção: o percurso mais recente de
  cada aparelho é sempre refeito, porque o que chega depois pode mostrar que
  ele continuou.

  O estado vive no banco, não em memória: reiniciar o servidor no meio de um
  percurso não perde nada.
  """

  import Ecto.Query

  alias Farol.Acesso.Aparelho
  alias Farol.Localizacao.Posicao
  alias Farol.Lugares
  alias Farol.Percursos.{Percurso, Segmentacao}
  alias Farol.Repo

  # Tolerância da simplificação do traçado, em graus (~10 m).
  @tolerancia_do_tracado 0.0001
  # Leitura pior que isso não diz por onde o aparelho passou.
  @precisao_maxima_m 100
  # Teto das leituras que entram na conta de uma vez. Dez dias de um aparelho
  # que roda três horas por dia lendo a cada 3 s dão 36 mil.
  @leituras_maximas 50_000
  # Teto do que uma consulta por período devolve: dez dias de um grupo cabem com folga.
  @maximo_no_periodo 1_000

  @doc """
  Recebe as posições novas de um lote, em qualquer ordem, e atualiza os
  percursos do aparelho. Devolve os que foram concluídos por este lote.
  """
  def acompanhar(_aparelho_id, []), do: []

  def acompanhar(aparelho_id, posicoes) do
    mais_nova = posicoes |> Enum.map(& &1.registrada_em) |> Enum.max(DateTime)
    atualizar(aparelho_id, mais_nova, nil)
  end

  @doc """
  Confere se o percurso em aberto acabou: parado, o aparelho desliga o GPS e
  para de mandar posição, e esse silêncio conta como tempo no lugar. Devolve os
  percursos concluídos por esta conferência.
  """
  def conferir(aparelho_id, agora \\ DateTime.utc_now()) do
    atualizar(aparelho_id, nil, agora)
  end

  @doc """
  Confere os percursos em andamento do grupo de quem está sem se mover há
  tempo de parada, e avisa o grupo dos que acabaram.

  Roda quando alguém vai ler os percursos, e não num relógio: o banco hospedado
  dorme sem uso e cobra por hora acordado, e fechar o percurso de quem ninguém
  está olhando pode esperar a próxima posição do aparelho.
  """
  def conferir_do_grupo(%Aparelho{grupo_id: grupo_id}, agora \\ DateTime.utc_now()) do
    limite = DateTime.add(agora, -Segmentacao.parada_minima_s(), :second)

    from(p in Percurso,
      where: p.grupo_id == ^grupo_id and is_nil(p.fim_em) and p.ultima_posicao_em < ^limite,
      select: p.aparelho_id
    )
    |> Repo.all()
    |> Enum.flat_map(&conferir(&1, agora))
    |> anunciar()
  end

  @doc "Avisa o grupo de cada percurso concluído."
  def anunciar(concluidos) do
    for percurso <- concluidos do
      FarolWeb.Endpoint.broadcast("grupo:#{percurso.grupo_id}", "percurso", %{id: percurso.id})
    end

    :ok
  end

  @doc """
  Apaga os percursos de um aparelho e os refaz a partir das posições guardadas.
  Não avisa ninguém: serve para corrigir o que já estava gravado.
  """
  def refazer(aparelho_id, agora \\ DateTime.utc_now()) do
    {:ok, quantos} =
      Repo.transaction(fn ->
        case travar(aparelho_id) do
          nil ->
            0

          aparelho ->
            Repo.delete_all(from p in Percurso, where: p.aparelho_id == ^aparelho_id)
            derivar(aparelho, nil, agora)
            Repo.aggregate(from(p in Percurso, where: p.aparelho_id == ^aparelho_id), :count)
        end
      end)

    quantos
  end

  @doc "Refaz os percursos de todos os aparelhos. Devolve quantos percursos ficaram."
  def refazer_todos(agora \\ DateTime.utc_now()) do
    from(a in Aparelho, select: a.id)
    |> Repo.all()
    |> Enum.reduce(0, fn aparelho_id, total -> total + refazer(aparelho_id, agora) end)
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

  @doc """
  Percursos concluídos do grupo que começaram dentro de um intervalo, do mais
  antigo para o mais novo, com o nome do aparelho. É o que alimenta o resumo
  da semana.
  """
  def do_grupo(%Aparelho{grupo_id: grupo_id}, de, ate) do
    Repo.all(
      from p in Percurso,
        join: a in assoc(p, :aparelho),
        where: p.grupo_id == ^grupo_id and not is_nil(p.fim_em),
        where: p.inicio_em >= ^de and p.inicio_em < ^ate,
        order_by: p.inicio_em,
        limit: @maximo_no_periodo,
        select: {p, a.nome}
    )
  end

  @doc """
  Percursos de um aparelho do mesmo grupo dentro de um intervalo, do mais
  antigo para o mais novo, cada um com o traçado como lista de [lon, lat]. O
  que ainda está em andamento entra, com `fim_em` nulo.
  """
  def do_aparelho(%Aparelho{grupo_id: grupo_id}, aparelho_id, de, ate) do
    from(p in Percurso,
      where: p.grupo_id == ^grupo_id and p.aparelho_id == ^aparelho_id,
      where: p.inicio_em < ^ate and p.ultima_posicao_em >= ^de,
      order_by: p.inicio_em,
      select: {p, fragment("ST_AsGeoJSON(tracado, 5)")}
    )
    |> Repo.all()
    |> Enum.map(fn {percurso, geojson} -> {percurso, coordenadas(geojson)} end)
  end

  @doc "Traçado de um percurso do mesmo grupo, como lista de [lon, lat]. Outro grupo responde como inexistente."
  def tracado(%Aparelho{grupo_id: grupo_id}, id) do
    with {:ok, id} <- Ecto.UUID.cast(id),
         %{rows: [[geojson]]} when is_binary(geojson) <-
           Repo.query!(
             "SELECT ST_AsGeoJSON(tracado, 5) FROM percursos WHERE id = $1 AND grupo_id = $2 AND fim_em IS NOT NULL",
             [Ecto.UUID.dump!(id), Ecto.UUID.dump!(grupo_id)]
           ) do
      {:ok, coordenadas(geojson)}
    else
      _ -> {:error, :nao_encontrado}
    end
  end

  defp coordenadas(nil), do: []
  defp coordenadas(geojson), do: Jason.decode!(geojson)["coordinates"]

  defp atualizar(aparelho_id, mais_nova, agora) do
    {:ok, resultado} =
      Repo.transaction(fn ->
        # Trava o aparelho: dois lotes do mesmo aparelho não refazem o mesmo percurso.
        aparelho = travar(aparelho_id)
        ultimo = aparelho && ultimo_de(aparelho_id)

        cond do
          # Removido do grupo entre a leitura e a conferência.
          is_nil(aparelho) -> []
          # Lote atrasado, de antes do que ainda pode mudar: fica só no histórico.
          antes_da_janela?(ultimo, mais_nova) -> []
          true -> derivar(aparelho, ultimo, agora)
        end
      end)

    resultado
  end

  defp travar(aparelho_id) do
    Repo.one(from a in Aparelho, where: a.id == ^aparelho_id, lock: "FOR UPDATE")
  end

  defp ultimo_de(aparelho_id) do
    Repo.one(
      from p in Percurso,
        where: p.aparelho_id == ^aparelho_id,
        order_by: [desc: p.inicio_em],
        limit: 1
    )
  end

  defp antes_da_janela?(%Percurso{origem_em: desde}, %DateTime{} = mais_nova),
    do: DateTime.compare(mais_nova, desde) == :lt

  defp antes_da_janela?(_ultimo, _mais_nova), do: false

  # Refaz do último percurso gravado em diante. A janela começa na parada de
  # onde ele saiu: as mesmas posições dão de novo o mesmo percurso, e as que
  # chegaram depois dizem se ele continuou, se acabou ou se já há outro.
  defp derivar(aparelho, ultimo, agora) do
    case leituras(aparelho.id, ultimo && ultimo.origem_em) do
      [] -> []
      leituras -> gravar(aparelho, ultimo, Segmentacao.separar(leituras, ate(leituras, agora)))
    end
  end

  # As mais recentes, até o teto, devolvidas em ordem de horário.
  defp leituras(aparelho_id, desde) do
    consulta =
      from p in Posicao,
        where: p.aparelho_id == ^aparelho_id and p.precisao_m <= ^@precisao_maxima_m,
        order_by: [desc: p.registrada_em, desc: p.id],
        limit: @leituras_maximas,
        select: %{
          em: p.registrada_em,
          lat: p.lat,
          lon: p.lon,
          precisao_m: p.precisao_m,
          velocidade_ms: p.velocidade_ms,
          estado: p.estado,
          recebida_em: p.inserted_at
        }

    if(desde, do: where(consulta, [p], p.registrada_em >= ^desde), else: consulta)
    |> Repo.all()
    |> Enum.reverse()
  end

  # Até quando se sabe que o aparelho não mandou mais nada. No lote que acabou
  # de chegar, é a última posição. Na conferência, soma o tempo desde que o
  # servidor ouviu o aparelho pela última vez; conta desde o recebimento, e não
  # desde o horário da posição, porque fila que subiu atrasada não é silêncio.
  defp ate(leituras, nil), do: List.last(leituras).em

  defp ate(leituras, agora) do
    ouvido_em = leituras |> Enum.map(& &1.recebida_em) |> Enum.max(DateTime)
    silencio_us = max(DateTime.diff(agora, ouvido_em, :microsecond), 0)
    DateTime.add(List.last(leituras).em, silencio_us, :microsecond)
  end

  # O primeiro percurso da janela é o último gravado, refeito; os outros são novos.
  defp gravar(aparelho, nil, viagens), do: inserir(aparelho, viagens)

  # Com mais posições, o que parecia percurso não chegou a ser um.
  defp gravar(_aparelho, %Percurso{} = ultimo, []) do
    Repo.delete!(ultimo)
    []
  end

  defp gravar(aparelho, %Percurso{} = ultimo, [refeito | novos]) do
    atualizado = regravar(ultimo, refeito)
    concluiu_agora? = is_nil(ultimo.fim_em) and not is_nil(atualizado.fim_em)

    if(concluiu_agora?, do: [atualizado], else: []) ++ inserir(aparelho, novos)
  end

  defp inserir(aparelho, viagens) do
    for viagem <- viagens,
        percurso = inserir_um(aparelho, viagem),
        not is_nil(percurso.fim_em),
        do: percurso
  end

  defp inserir_um(aparelho, viagem) do
    percurso =
      %Percurso{aparelho_id: aparelho.id, grupo_id: aparelho.grupo_id}
      |> Ecto.Changeset.change(numeros(viagem))
      |> Ecto.Changeset.change(
        origem: lugar(aparelho.grupo_id, viagem.saida),
        destino: lugar(aparelho.grupo_id, viagem.chegada)
      )
      |> Repo.insert!()

    tracar(percurso, viagem.tracado)
    percurso
  end

  defp regravar(%Percurso{} = ultimo, viagem) do
    mudanca = Ecto.Changeset.change(ultimo, numeros(viagem))

    # O lugar só é procurado de novo se a ponta do percurso mudou.
    mudanca =
      mudanca
      |> Ecto.Changeset.change(
        if(Map.has_key?(mudanca.changes, :origem_em),
          do: %{origem: lugar(ultimo.grupo_id, viagem.saida)},
          else: %{}
        )
      )
      |> Ecto.Changeset.change(
        if(Map.has_key?(mudanca.changes, :fim_em),
          do: %{destino: lugar(ultimo.grupo_id, viagem.chegada)},
          else: %{}
        )
      )

    # Aparelho parado manda posição o dia todo e o último percurso não muda mais.
    if mudanca.changes == %{} do
      ultimo
    else
      atualizado = Repo.update!(mudanca)
      tracar(atualizado, viagem.tracado)
      atualizado
    end
  end

  defp numeros(viagem) do
    Map.take(viagem, [
      :origem_em,
      :inicio_em,
      :fim_em,
      :ultima_posicao_em,
      :distancia_m,
      :duracao_s,
      :parado_s,
      :velocidade_media_ms,
      :velocidade_maxima_ms,
      :modo
    ])
  end

  defp lugar(_grupo_id, nil), do: nil

  defp lugar(grupo_id, %{lat: lat, lon: lon, precisao: precisao}) do
    lugar = Lugares.em(grupo_id, lat, lon, precisao)
    lugar && lugar.nome
  end

  defp tracar(%Percurso{id: id}, vertices) do
    {lons, lats} = vertices |> Enum.map(fn [lon, lat] -> {lon, lat} end) |> Enum.unzip()

    Repo.query!(
      """
      UPDATE percursos SET tracado = ST_Simplify(
        ST_SetSRID(ST_MakeLine(ARRAY(
          SELECT ST_MakePoint(lon, lat)
          FROM unnest($1::float8[], $2::float8[]) WITH ORDINALITY AS vertice(lon, lat, ordem)
          ORDER BY ordem
        )), 4326), $3)
      WHERE id = $4
      """,
      [lons, lats, @tolerancia_do_tracado, Ecto.UUID.dump!(id)]
    )
  end
end
