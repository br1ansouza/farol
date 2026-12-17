defmodule Farol.Percursos.Segmentacao do
  @moduledoc """
  Separa as leituras de um aparelho em paradas e viagens, olhando só para onde
  ele esteve e quando.

  Parada é ficar no mesmo lugar por dez minutos ou mais. Viagem é o que
  acontece entre duas paradas. Por isso a volta de um lugar onde a pessoa ficou
  é sempre outra viagem, e uma parada curta (semáforo, posto, fila) não corta a
  viagem em duas.

  O estado que o aparelho informa (parado, andando, em veículo) não decide onde
  a viagem começa nem onde termina: ele erra, e a posição não. Entra só como
  desempate na hora de dizer se a viagem foi a pé ou de veículo.

  Aqui não há banco nem relógio: as mesmas leituras dão sempre as mesmas viagens.
  """

  # Ficar no lugar por menos que isto é só uma pausa no caminho.
  @parada_minima_s 10 * 60
  # "No mesmo lugar": o mesmo raio da cerca que o aparelho arma quando para. A
  # margem de erro de cada leitura soma a ele.
  @raio_da_parada_m 150
  # Com o aparelho visto no lugar por este tempo, o intervalo sem leitura que vem
  # depois é ele parado, com o GPS desligado.
  @permanencia_vista_s 2 * 60
  # Sem ter sido visto parado, um intervalo sem leitura só é parada se o aparelho
  # quase não saiu do lugar. Acima disto ele seguia viagem e a coleta falhou.
  @velocidade_de_buraco_ms 2.0
  # A chegada é a primeira leitura já no ponto onde o aparelho ficou, e não a que
  # entrou no raio da parada, até 150 m antes.
  @raio_de_chegada_m 50
  @chegada_maxima_s 5 * 60
  @saida_maxima_s 5 * 60
  # Nenhuma leitura pesa mais que isto na conta de onde o aparelho ficou.
  @peso_maximo_s 10 * 60
  # Quando a cerca avisa a saída o aparelho já andou. O trecho que faltou entra
  # na viagem, e a hora da partida é estimada pelo ritmo dos primeiros minutos.
  @janela_do_ritmo_s 3 * 60
  @ritmo_minimo_ms 1.0
  @ritmo_padrao_ms 8.0
  @atraso_da_cerca_s 150
  # ~50 km/h: mais que isso, na cidade, o trecho sem leitura não foi feito.
  @ritmo_urbano_ms 14.0
  # Leitura a menos que isto da anterior não entra na distância: parado, o GPS
  # treme alguns metros, e a soma desse tremor não é caminho percorrido.
  @passo_minimo_m 15
  # Acima de qualquer veículo terrestre: leitura que exigiria isto é erro.
  @velocidade_impossivel_ms 70
  # Pausa no caminho: ficou a poucos metros do mesmo ponto por este tempo.
  @raio_da_pausa_m 25
  @pausa_minima_s 20
  # ~24 km/h, o limiar que o Life360 usa: ninguém anda a pé nessa velocidade.
  @velocidade_de_veiculo_ms 6.7
  # ~12 km/h de ritmo, sem contar o tempo parado, separa caminhada e corrida de veículo.
  @media_maxima_a_pe_ms 3.5
  # Quem caminha não passa disto (~11 km/h) nem por um instante; veículo em
  # trânsito lento passa. Só aqui o estado informado pelo aparelho é ouvido.
  @pico_maximo_a_pe_ms 3.0
  # Velocidade entre duas leituras só vale com este intervalo entre elas.
  @intervalo_da_velocidade_s 20
  # Abaixo disto não é percurso: é manobra, ida até o carro ou ruído de GPS.
  @distancia_minima_m 500
  @distancia_minima_a_pe_m 400
  @duracao_minima_a_pe_s 4 * 60
  # "Caminhada" mais lenta que isto (~1,8 km/h) é leitura ruim de quem não saiu do lugar.
  @media_minima_a_pe_ms 0.5
  # Uma ou duas leituras fora do lugar podem ser erro; a partir daqui, não.
  @leituras_minimas 3
  # O aparelho lê no máximo a cada 3 s. Leitura mais colada que isto na anterior
  # não acrescenta nada, e é ela que deixaria a busca de paradas cara: sem este
  # piso, quem manda milhares de posições no mesmo minuto faz cada lote custar
  # o quadrado do que já mandou.
  @intervalo_minimo_us 1_000_000

  @doc "Tempo no mesmo lugar, em segundos, a partir do qual a viagem acabou."
  def parada_minima_s, do: @parada_minima_s

  @doc """
  Recebe as leituras de um aparelho em ordem de horário e devolve as viagens
  que elas formam.

  `ate` é até quando se sabe que não chegou mais nada: aparelho que parou
  desliga o GPS, e o silêncio conta como tempo parado. A viagem ainda em
  andamento vem com `fim_em` nulo.
  """
  def separar([], _ate), do: []

  def separar(leituras, ate) do
    pontos = leituras |> Enum.map(&ponto/1) |> espacadas() |> sem_saltos() |> List.to_tuple()
    ate_us = max(DateTime.to_unix(ate, :microsecond), elem(pontos, tuple_size(pontos) - 1).us)

    viagens(pontos, pontos |> paradas(ate_us, 0, []) |> juntar())
  end

  defp ponto(leitura) do
    %{
      em: leitura.em,
      us: DateTime.to_unix(leitura.em, :microsecond),
      lat: leitura.lat,
      lon: leitura.lon,
      precisao: leitura.precisao_m,
      velocidade: leitura.velocidade_ms,
      em_veiculo: leitura.estado == "em_veiculo"
    }
  end

  defp espacadas([primeira | resto]) do
    {mantidas, _ultima} =
      Enum.reduce(resto, {[primeira], primeira}, fn ponto, {mantidas, ultima} ->
        if ponto.us - ultima.us >= @intervalo_minimo_us,
          do: {[ponto | mantidas], ponto},
          else: {mantidas, ultima}
      end)

    Enum.reverse(mantidas)
  end

  # Uma leitura sozinha a uma distância impossível da anterior, com a seguinte de
  # volta ao caminho, é erro de GPS.
  defp sem_saltos([a, b, c | resto]) do
    if impossivel?(a, b) and not impossivel?(a, c),
      do: sem_saltos([a, c | resto]),
      else: [a | sem_saltos([b, c | resto])]
  end

  defp sem_saltos(poucas), do: poucas

  defp impossivel?(a, b), do: metros(a, b) > @velocidade_impossivel_ms * max(segundos(a, b), 1.0)

  # Procura a parada a partir de cada leitura: enquanto as seguintes ficam em
  # volta dela, o aparelho não saiu do lugar.
  defp paradas(pontos, _ate_us, i, achadas) when i >= tuple_size(pontos),
    do: Enum.reverse(achadas)

  defp paradas(pontos, ate_us, i, achadas) do
    j = ate_onde_fica(pontos, i)

    if parada?(pontos, i, j, ate_us) do
      parada = parada(pontos, i, j, ate_us)
      paradas(pontos, ate_us, parada.ate + 1, [parada | achadas])
    else
      paradas(pontos, ate_us, i + 1, achadas)
    end
  end

  defp ate_onde_fica(pontos, i) do
    ancora = elem(pontos, i)

    Enum.reduce_while((i + 1)..(tuple_size(pontos) - 1)//1, i, fn k, _ate_aqui ->
      ponto = elem(pontos, k)
      raio = @raio_da_parada_m + max(ancora.precisao, ponto.precisao)
      if metros(ancora, ponto) <= raio, do: {:cont, k}, else: {:halt, k - 1}
    end)
  end

  defp parada?(pontos, i, j, ate_us) do
    primeira = elem(pontos, i)
    ultima = elem(pontos, j)
    vista_s = segundos(primeira, ultima)

    cond do
      vista_s >= @parada_minima_s ->
        true

      # Não há leitura depois: o silêncio conta como tempo parado.
      j == tuple_size(pontos) - 1 ->
        (ate_us - primeira.us) / 1_000_000 >= @parada_minima_s

      true ->
        seguinte = elem(pontos, j + 1)

        segundos(primeira, seguinte) >= @parada_minima_s and
          (vista_s >= @permanencia_vista_s or
             rapidez(ultima, seguinte) < @velocidade_de_buraco_ms)
    end
  end

  defp parada(pontos, i, j, ate_us) do
    dentro = for k <- i..j, do: elem(pontos, k)
    primeira = hd(dentro)
    depois_us = if j < tuple_size(pontos) - 1, do: elem(pontos, j + 1).us, else: ate_us
    pesos = pesos(dentro, depois_us)

    centro = %{
      lat: mediana(Enum.map(dentro, & &1.lat), pesos),
      lon: mediana(Enum.map(dentro, & &1.lon), pesos),
      precisao: mediana(Enum.map(dentro, & &1.precisao), pesos)
    }

    chegada =
      Enum.find(i..j, i, fn k ->
        ponto = elem(pontos, k)

        metros(ponto, centro) <= @raio_de_chegada_m and
          segundos(primeira, ponto) <= @chegada_maxima_s
      end)

    # A parada foi achada em volta da primeira leitura, que ainda é da chegada e
    # pode estar a 150 m do ponto onde o aparelho ficou. Ela acaba na última
    # leitura em volta desse ponto: sair para o lado de onde veio também é sair.
    em_volta =
      Enum.reduce_while((chegada + 1)..j//1, chegada, fn k, _ate_aqui ->
        ponto = elem(pontos, k)

        if metros(ponto, centro) <= @raio_da_parada_m + ponto.precisao,
          do: {:cont, k},
          else: {:halt, k - 1}
      end)

    ate = ultima_no_lugar(pontos, chegada, em_volta, centro)

    %{de: i, chegada: chegada, ate: ate, centro: centro}
  end

  # A saída, como a chegada, é no ponto onde o aparelho estava: as leituras dos
  # últimos minutos que já se afastam dele são o começo da viagem seguinte.
  defp ultima_no_lugar(pontos, chegada, em_volta, _centro)
       when em_volta == tuple_size(pontos) - 1,
       do: max(em_volta, chegada)

  defp ultima_no_lugar(pontos, chegada, em_volta, centro) do
    fora = elem(pontos, em_volta + 1)

    Enum.find(em_volta..chegada//-1, chegada, fn k ->
      ponto = elem(pontos, k)

      # Leitura imprecisa perto do ponto não é sinal de que o aparelho saiu.
      metros(ponto, centro) <= @raio_de_chegada_m + ponto.precisao or
        segundos(ponto, fora) > @saida_maxima_s
    end)
  end

  # Onde o aparelho ficou é onde ele passou mais tempo, pelas leituras mais
  # precisas. Cada leitura pesa o tempo até a seguinte (as da chegada, segundos; a
  # última antes de o GPS desligar, minutos) dividido pelo quadrado da margem de erro.
  defp pesos(dentro, depois_us) do
    seguintes = dentro |> tl() |> Enum.map(& &1.us) |> Kernel.++([depois_us])

    for {ponto, seguinte_us} <- Enum.zip(dentro, seguintes) do
      tempo = min((seguinte_us - ponto.us) / 1_000_000, @peso_maximo_s)
      max(tempo, 1.0) / (ponto.precisao * ponto.precisao)
    end
  end

  # Uma ou duas leituras tortas no meio de uma parada longa a partem em duas, no
  # mesmo lugar. É a mesma parada, e o ponto dela é o da parte mais precisa.
  defp juntar([anterior, atual | resto]) do
    if atual.chegada - anterior.ate - 1 < @leituras_minimas and mesmo_lugar?(anterior, atual) do
      centro = Enum.min_by([anterior.centro, atual.centro], & &1.precisao)
      juntar([%{anterior | ate: atual.ate, centro: centro} | resto])
    else
      [anterior | juntar([atual | resto])]
    end
  end

  defp juntar(poucas), do: poucas

  # Viagem é o trecho de leituras entre uma parada e a seguinte. Antes da
  # primeira parada e depois da última também pode haver uma.
  defp viagens(pontos, paradas) do
    ultimo = tuple_size(pontos) - 1

    for {origem, destino} <- Enum.zip([nil | paradas], paradas ++ [nil]),
        de = if(origem, do: origem.ate + 1, else: 0),
        ate = if(destino, do: destino.chegada - 1, else: ultimo),
        de <= ate,
        viagem = viagem(pontos, de, ate, origem, destino),
        vale?(viagem) do
      Map.drop(viagem, [:leituras])
    end
  end

  defp viagem(pontos, de, ate, origem, destino) do
    movimento = for k <- de..ate, do: elem(pontos, k)
    partida = partida(origem, pontos, movimento)
    chegada = chegada(destino, pontos, movimento)
    tracado = caminho(origem, movimento, destino)

    distancia = comprimento(tracado)
    duracao = max(chegada.us - partida.us, 0) / 1_000_000
    media = if duracao > 0, do: distancia / duracao, else: 0.0
    maxima = maxima(movimento)
    parado = tempo_em_pausa(movimento)
    # A pé ou de veículo se decide pelo ritmo enquanto andava: o tempo parado no
    # caminho, ou já no destino, não faz de uma viagem de carro uma caminhada.
    ritmo = distancia / max(duracao - parado, 1.0)

    %{
      origem_em: partida.parado_desde,
      inicio_em: DateTime.from_unix!(partida.us, :microsecond),
      fim_em: chegada.em,
      ultima_posicao_em: chegada.ultima_em,
      distancia_m: distancia,
      duracao_s: trunc(duracao),
      parado_s: parado,
      velocidade_media_ms: media,
      velocidade_maxima_ms: maxima,
      modo: modo(movimento, ritmo, maxima),
      tracado: Enum.map(tracado, &[&1.lon, &1.lat]),
      saida: partida.lugar,
      chegada: chegada.lugar,
      leituras: length(movimento)
    }
  end

  # De onde e quando a viagem saiu. Sem parada antes, é a primeira leitura.
  defp partida(nil, _pontos, [primeira | _]),
    do: %{parado_desde: primeira.em, us: primeira.us, lugar: primeira}

  defp partida(origem, pontos, [primeira | _] = movimento) do
    ultima_na_origem = elem(pontos, origem.ate)
    trecho = metros(origem.centro, primeira)
    ida_s = trecho / ritmo_do_trecho(trecho, movimento)

    %{
      parado_desde: elem(pontos, origem.de).em,
      us: max(ultima_na_origem.us, primeira.us - trunc(ida_s * 1_000_000)),
      lugar: origem.centro
    }
  end

  # Aonde e quando chegou. Sem parada depois, a viagem segue em andamento.
  defp chegada(nil, _pontos, movimento) do
    ultima = List.last(movimento)
    %{em: nil, ultima_em: ultima.em, us: ultima.us, lugar: nil}
  end

  defp chegada(destino, pontos, _movimento) do
    primeira = elem(pontos, destino.chegada)
    %{em: primeira.em, ultima_em: primeira.em, us: primeira.us, lugar: destino.centro}
  end

  # O trecho sem leitura, da parada até a primeira leitura, foi feito pelo menos
  # no ritmo que as leituras seguintes mostram. E, como a cerca do aparelho
  # costuma avisar a saída em dois ou três minutos, uma primeira leitura já longe
  # diz que ele saiu depressa, mesmo que tenha andado devagar depois.
  defp ritmo_do_trecho(trecho, movimento) do
    pela_cerca = min((trecho - @raio_da_parada_m) / @atraso_da_cerca_s, @ritmo_urbano_ms)
    max(ritmo_inicial(movimento), pela_cerca)
  end

  # O ritmo dos primeiros minutos, sem contar o tempo parado: quem chega logo
  # depois da primeira leitura não andou devagar, só parou.
  defp ritmo_inicial([primeira | resto]) do
    janela =
      case Enum.take_while(resto, &(segundos(primeira, &1) <= @janela_do_ritmo_s)) do
        [] -> Enum.take(resto, 1)
        proximas -> proximas
      end

    {metros, tempo} =
      [primeira | janela]
      |> Enum.chunk_every(2, 1, :discard)
      |> Enum.filter(fn [a, b] -> em_movimento?(a, b) end)
      |> Enum.reduce({0.0, 0.0}, fn [a, b], {metros, tempo} ->
        {metros + metros(a, b), tempo + segundos(a, b)}
      end)

    cond do
      tempo > 0 -> max(metros / tempo, @ritmo_minimo_ms)
      is_number(primeira.velocidade) -> max(primeira.velocidade, @ritmo_minimo_ms)
      true -> @ritmo_padrao_ms
    end
  end

  # Com GPS, vale a velocidade que ele informa: parado, a posição treme e o
  # deslocamento entre duas leituras engana.
  defp em_movimento?(_a, %{velocidade: velocidade}) when is_number(velocidade),
    do: velocidade >= @ritmo_minimo_ms

  defp em_movimento?(a, b), do: rapidez(a, b) >= @media_minima_a_pe_ms

  # O caminho começa onde o aparelho estava parado e termina onde ele parou.
  defp caminho(origem, movimento, destino) do
    partida = if origem, do: [origem.centro], else: []

    {vertices, _ultimo} =
      Enum.reduce(movimento, {partida, List.first(partida)}, fn ponto, {vertices, ultimo} ->
        if is_nil(ultimo) or metros(ultimo, ponto) >= max(@passo_minimo_m, ponto.precisao),
          do: {[ponto | vertices], ponto},
          else: {vertices, ultimo}
      end)

    # Em andamento, a linha vai até a última leitura, mesmo a poucos metros da anterior.
    fim = if destino, do: destino.centro, else: List.last(movimento)

    Enum.reverse(if hd(vertices) == fim, do: vertices, else: [fim | vertices])
  end

  defp comprimento(vertices) do
    vertices
    |> Enum.chunk_every(2, 1, :discard)
    |> Enum.reduce(0.0, fn [a, b], soma -> soma + metros(a, b) end)
  end

  # Máxima em janela de três leituras: um pico isolado de GPS não vira recorde.
  defp maxima(movimento) do
    movimento
    |> Enum.map(& &1.velocidade)
    |> Enum.chunk_every(3, 1, :discard)
    |> Enum.filter(fn janela -> Enum.all?(janela, &is_number/1) end)
    |> Enum.map(&(Enum.sum(&1) / 3))
    |> Enum.max(fn -> nil end)
  end

  # Leitura de rede não traz velocidade: vale o deslocamento entre duas delas.
  defp maior_deslocamento(movimento) do
    movimento
    |> Enum.chunk_every(2, 1, :discard)
    |> Enum.filter(fn [a, b] -> segundos(a, b) >= @intervalo_da_velocidade_s end)
    |> Enum.map(fn [a, b] -> rapidez(a, b) end)
    |> Enum.max(fn -> 0.0 end)
  end

  defp tempo_em_pausa([primeira | resto]) do
    {total, ancora, ultima} =
      Enum.reduce(resto, {0.0, primeira, primeira}, fn ponto, {total, ancora, ultima} ->
        if metros(ancora, ponto) <= @raio_da_pausa_m + min(ponto.precisao, 50),
          do: {total, ancora, ponto},
          else: {total + pausa(ancora, ultima), ponto, ponto}
      end)

    round(total + pausa(ancora, ultima))
  end

  defp pausa(ancora, ultima) do
    tempo = segundos(ancora, ultima)
    if tempo >= @pausa_minima_s, do: tempo, else: 0.0
  end

  defp modo(movimento, ritmo, maxima) do
    pico = max(maxima || 0.0, maior_deslocamento(movimento))
    dito_em_veiculo? = Enum.count(movimento, & &1.em_veiculo) * 2 >= length(movimento)

    veiculo? =
      pico >= @velocidade_de_veiculo_ms or ritmo > @media_maxima_a_pe_ms or
        (dito_em_veiculo? and pico > @pico_maximo_a_pe_ms)

    if veiculo?, do: "veiculo", else: "a_pe"
  end

  defp vale?(viagem) do
    numeros? =
      case viagem.modo do
        "veiculo" ->
          viagem.distancia_m >= @distancia_minima_m

        "a_pe" ->
          viagem.distancia_m >= @distancia_minima_a_pe_m and
            viagem.duracao_s >= @duracao_minima_a_pe_s and
            viagem.velocidade_media_ms >= @media_minima_a_pe_ms
      end

    # Uma viagem que acabou de começar só aparece com leituras suficientes para
    # não ser uma posição errada de quem continua parado.
    comecando? = is_nil(viagem.fim_em) and viagem.leituras < @leituras_minimas

    numeros? and not comecando?
  end

  defp mesmo_lugar?(origem, destino),
    do: metros(origem.centro, destino.centro) <= @raio_da_parada_m

  defp rapidez(a, b) do
    tempo = segundos(a, b)
    if tempo > 0, do: metros(a, b) / tempo, else: 0.0
  end

  defp segundos(a, b), do: (b.us - a.us) / 1_000_000

  # Mediana ponderada: o valor em que a soma dos pesos chega à metade.
  defp mediana(valores, pesos) do
    metade = Enum.sum(pesos) / 2

    valores
    |> Enum.zip(pesos)
    |> Enum.sort()
    |> Enum.reduce_while(0.0, fn {valor, peso}, soma ->
      if soma + peso >= metade, do: {:halt, valor}, else: {:cont, soma + peso}
    end)
  end

  @raio_da_terra_m 6_371_008.8

  # Distância em metros entre dois pontos, pela fórmula do haversine.
  defp metros(a, b) do
    graus = :math.pi() / 180
    d_lat = (b.lat - a.lat) * graus
    d_lon = (b.lon - a.lon) * graus

    h =
      :math.pow(:math.sin(d_lat / 2), 2) +
        :math.cos(a.lat * graus) * :math.cos(b.lat * graus) * :math.pow(:math.sin(d_lon / 2), 2)

    2 * @raio_da_terra_m * :math.asin(:math.sqrt(min(h, 1.0)))
  end
end
