defmodule Farol.PercursosTest do
  use Farol.DataCase, async: true

  import Farol.AcessoFixtures

  alias Farol.AparelhoSimulado
  alias Farol.Localizacao
  alias Farol.Lugares
  alias Farol.Percursos
  alias Farol.Percursos.Percurso

  # Coordenadas inventadas, no meio do Atlântico, numa linha rumo ao norte.
  @inicio ~U[2026-12-07 12:00:00.000000Z]
  @agora ~U[2026-12-07 14:00:00.000000Z]
  @metros_por_grau 111_195.08

  defp posicao(segundos, metros_ao_norte, opcoes \\ []) do
    quando = DateTime.add(@inicio, round(segundos * 1000), :millisecond)

    %{
      "id" => Ecto.UUID.generate(),
      "registrada_em" => DateTime.to_iso8601(quando),
      "lat" => -30.5 + metros_ao_norte / @metros_por_grau,
      "lon" => -20.25,
      "precisao_m" => Keyword.get(opcoes, :precisao, 8.0),
      "velocidade_ms" => Keyword.get(opcoes, :velocidade, 15.0),
      "estado" => Keyword.get(opcoes, :estado, "em_veiculo")
    }
  end

  # GPS em percurso a 15 m/s: uma leitura a cada ~5 s, com o horário em
  # milissegundos quebrados, como o aparelho manda de verdade.
  defp de_carro(partida_s, do_metro, ate_o_metro) do
    passos = round(abs(ate_o_metro - do_metro) / 75)
    sentido = if ate_o_metro >= do_metro, do: 1, else: -1

    for i <- 0..passos do
      posicao(partida_s + i * 5 + rem(i * 337, 900) / 1000, do_metro + sentido * i * 75)
    end
  end

  # Chegou: o GPS segue ligado por quatro minutos, até o aparelho se dar por parado.
  defp parado(de_s, metros) do
    for s <- de_s..(de_s + 235)//5,
        do: posicao(s + 0.4, metros, velocidade: 0.0, estado: "parado")
  end

  defp enviar(aparelho, posicoes) do
    {:ok, _} = Localizacao.registrar_lote(aparelho.id, posicoes, @agora)
  end

  # Em lotes de trinta segundos, como o aparelho envia durante o percurso.
  defp enviar_em_lotes(aparelho, posicoes) do
    posicoes |> Enum.chunk_every(6) |> Enum.each(&enviar(aparelho, &1))
  end

  # O servidor ouviu o aparelho agora; a conferência acontece minutos depois.
  defp conferir_depois_de(aparelho, minutos) do
    Percursos.conferir(aparelho.id, DateTime.add(DateTime.utc_now(), minutos * 60, :second))
  end

  defp segundos(instante), do: DateTime.diff(instante, @inicio, :millisecond) / 1000

  defp ida(aparelho) do
    enviar_em_lotes(aparelho, de_carro(0, 0, 9_000) ++ parado(605, 9_000))
  end

  test "detecta início e fim sozinho e calcula os números do percurso" do
    %{aparelho: aparelho} = grupo_fixture()

    for {nome, metros} <- [{"Casa", 0}, {"Trabalho", 9_000}] do
      {:ok, _} =
        Lugares.criar(aparelho, %{
          "nome" => nome,
          "lat" => -30.5 + metros / @metros_por_grau,
          "lon" => -20.25,
          "raio_m" => 20
        })
    end

    ida(aparelho)
    # Parado há quatro minutos: ainda pode ser só uma pausa.
    assert Percursos.listar(aparelho) == []
    assert conferir_depois_de(aparelho, 3) == []

    assert [concluido] = conferir_depois_de(aparelho, 7)
    assert [{percurso, "Primeiro"}] = Percursos.listar(aparelho)
    assert percurso.id == concluido.id
    assert percurso.origem == "Casa"
    assert percurso.destino == "Trabalho"
    assert percurso.modo == "veiculo"
    assert_in_delta percurso.duracao_s, 600, 6
    assert_in_delta percurso.distancia_m, 9_000, 50
    assert_in_delta percurso.velocidade_media_ms, 15.0, 0.3
    assert_in_delta percurso.velocidade_maxima_ms, 15.0, 0.1
    assert DateTime.compare(percurso.inicio_em, @inicio) == :eq
    assert_in_delta segundos(percurso.fim_em), 600, 6

    # Conferir de novo não conclui duas vezes.
    assert conferir_depois_de(aparelho, 30) == []
  end

  test "horário em milissegundos não corta o percurso" do
    %{aparelho: aparelho} = grupo_fixture()

    # 20 km em 22 minutos, cruzando a virada da hora: 12:50 a 13:12.
    enviar_em_lotes(aparelho, de_carro(3_000, 0, 20_025) ++ parado(4_340, 20_025))

    assert [percurso] = conferir_depois_de(aparelho, 7)
    assert_in_delta percurso.distancia_m, 20_025, 60
    assert_in_delta percurso.duracao_s, 1_335, 6
  end

  test "lotes em pedaços dão o mesmo percurso, e reenviar não duplica" do
    %{aparelho: aparelho} = grupo_fixture()
    viagem = de_carro(0, 0, 9_000)
    {primeira_metade, segunda_metade} = Enum.split(viagem, 60)

    enviar(aparelho, primeira_metade)
    assert [em_andamento] = Repo.all(Percurso)
    assert em_andamento.fim_em == nil

    enviar(aparelho, segunda_metade)
    enviar(aparelho, parado(605, 9_000))
    enviar(aparelho, segunda_metade ++ parado(605, 9_000))

    assert [percurso] = conferir_depois_de(aparelho, 7)
    assert percurso.id == em_andamento.id
    assert_in_delta percurso.duracao_s, 600, 6
    assert [_um_so] = Repo.all(Percurso)
  end

  test "ficar mais de dez minutos no lugar faz da volta outro percurso" do
    %{aparelho: aparelho} = grupo_fixture()

    ida(aparelho)
    # Vinte minutos depois sai de volta; a primeira leitura já vem 700 m adiante.
    enviar_em_lotes(aparelho, de_carro(1_860, 8_300, 0) ++ parado(2_420, 0))
    conferir_depois_de(aparelho, 7)

    assert [{volta, _}, {ida, _}] = Percursos.listar(aparelho)
    assert_in_delta ida.distancia_m, 9_000, 50
    assert_in_delta ida.duracao_s, 600, 6
    assert_in_delta volta.distancia_m, 9_000, 60
    assert_in_delta volta.duracao_s, 600, 12
    assert DateTime.compare(volta.inicio_em, ida.fim_em) == :gt
  end

  test "parada de menos de dez minutos segue no mesmo percurso" do
    %{aparelho: aparelho} = grupo_fixture()

    # Seis minutos parado no meio do caminho.
    enviar_em_lotes(
      aparelho,
      de_carro(0, 0, 6_000) ++
        parado(405, 6_000) ++ de_carro(800, 6_600, 12_000) ++ parado(1_165, 12_000)
    )

    assert [percurso] = conferir_depois_de(aparelho, 7)
    assert_in_delta percurso.distancia_m, 12_000, 60
    assert_in_delta percurso.duracao_s, 1_160, 10
    assert_in_delta percurso.parado_s, 240, 15
    assert [_um_so] = Repo.all(Percurso)
  end

  test "a posição seguinte no mesmo lugar encerra o percurso sem esperar a conferência" do
    %{aparelho: aparelho} = grupo_fixture()

    ida(aparelho)
    assert Percursos.listar(aparelho) == []

    # Meia hora depois, a posição de rotina de quem continua parado.
    enviar(aparelho, [posicao(2_400, 9_010, precisao: 40.0, velocidade: nil, estado: "parado")])

    assert [{percurso, _}] = Percursos.listar(aparelho)
    assert_in_delta segundos(percurso.fim_em), 600, 6
  end

  test "caminhada vira percurso a pé" do
    %{aparelho: aparelho} = grupo_fixture()

    # Uma leitura de rede por minuto, sem velocidade, a 1,3 m/s, por vinte minutos.
    caminhada =
      for i <- 0..20 do
        posicao(i * 60 + 0.3, i * 80, precisao: 35.0, velocidade: nil, estado: "andando")
      end

    enviar(aparelho, caminhada)

    assert [percurso] = conferir_depois_de(aparelho, 11)
    assert percurso.modo == "a_pe"
    assert_in_delta percurso.distancia_m, 1_600, 30
    assert percurso.velocidade_maxima_ms == nil
  end

  test "deslocamento curto não é percurso" do
    %{aparelho: aparelho} = grupo_fixture()

    enviar_em_lotes(aparelho, de_carro(0, 0, 300) ++ parado(25, 300))

    assert conferir_depois_de(aparelho, 7) == []
    assert Repo.all(Percurso) == []
  end

  test "percurso em andamento aparece no histórico do dia, com o traçado, e não no feed" do
    %{aparelho: aparelho} = grupo_fixture()
    de = ~U[2026-12-07 00:00:00Z]
    ate = ~U[2026-12-08 00:00:00Z]

    enviar_em_lotes(aparelho, de_carro(0, 0, 4_500))

    assert Percursos.listar(aparelho) == []
    assert [{percurso, pontos}] = Percursos.do_aparelho(aparelho, aparelho.id, de, ate)
    assert percurso.fim_em == nil
    assert_in_delta percurso.distancia_m, 4_500, 50
    # Linha reta: a simplificação deixa só as pontas.
    assert [[-20.25, _], [-20.25, _]] = pontos
    assert {:error, :nao_encontrado} = Percursos.tracado(aparelho, percurso.id)
  end

  test "silêncio encerra o percurso; a fila que sobe depois mostra que ele continuou" do
    %{aparelho: aparelho} = grupo_fixture()

    # O aparelho ficou sem rede no meio do caminho.
    enviar_em_lotes(aparelho, de_carro(0, 0, 4_500))
    assert [cortado] = conferir_depois_de(aparelho, 11)
    assert_in_delta cortado.distancia_m, 4_500, 50

    # A rede volta e o resto sobe: ele nunca parou.
    enviar_em_lotes(aparelho, de_carro(305, 4_575, 9_000) ++ parado(605, 9_000))
    assert [reaberto] = Repo.all(Percurso)
    assert reaberto.id == cortado.id
    assert reaberto.fim_em == nil

    assert [inteiro] = conferir_depois_de(aparelho, 7)
    assert inteiro.id == cortado.id
    assert_in_delta inteiro.distancia_m, 9_000, 50
    assert_in_delta inteiro.duracao_s, 600, 6
  end

  test "ler os percursos do grupo fecha o de quem parou em silêncio e avisa o grupo" do
    %{aparelho: aparelho} = grupo_fixture()
    FarolWeb.Endpoint.subscribe("grupo:#{aparelho.grupo_id}")
    ida(aparelho)

    # O servidor acabou de ouvir o aparelho: ainda pode ser só uma pausa.
    assert Percursos.conferir_do_grupo(aparelho) == :ok
    assert Percursos.listar(aparelho) == []
    refute_receive %Phoenix.Socket.Broadcast{event: "percurso"}

    daqui_a_pouco = DateTime.add(DateTime.utc_now(), 7 * 60, :second)
    assert Percursos.conferir_do_grupo(aparelho, daqui_a_pouco) == :ok

    assert [{percurso, _}] = Percursos.listar(aparelho)
    id = percurso.id
    assert_receive %Phoenix.Socket.Broadcast{event: "percurso", payload: %{id: ^id}}
  end

  test "refazer reconstrói os percursos a partir das posições guardadas" do
    %{aparelho: aparelho} = grupo_fixture()

    ida(aparelho)
    enviar_em_lotes(aparelho, de_carro(1_860, 8_300, 0) ++ parado(2_420, 0))
    conferir_depois_de(aparelho, 7)

    antes =
      aparelho |> Percursos.listar() |> Enum.map(fn {p, _} -> {p.inicio_em, p.distancia_m} end)

    # Como ficou gravado pela versão com defeito: um percurso só, cortado.
    Repo.delete_all(from p in Percurso, where: p.inicio_em > ^DateTime.add(@inicio, 900, :second))
    Repo.update_all(Percurso, set: [distancia_m: 1_000.0, duracao_s: 360])

    assert Percursos.refazer(aparelho.id, DateTime.add(DateTime.utc_now(), 3_600, :second)) == 2

    depois =
      aparelho |> Percursos.listar() |> Enum.map(fn {p, _} -> {p.inicio_em, p.distancia_m} end)

    assert depois == antes
  end

  describe "um dia inteiro, como o aparelho coleta" do
    @roteiro [
      {:ficar, 2 * 3_600},
      {:dirigir, 12_000, 13.0},
      {:ficar, 45 * 60},
      {:dirigir, -12_000, 13.0},
      {:ficar, 30 * 60},
      {:andar, 900, 1.3},
      {:ficar, 15 * 60},
      {:andar, -900, 1.3},
      {:ficar, 3_600},
      {:dirigir, 5_000, 13.0},
      {:ficar, 6 * 60},
      {:dirigir, 5_000, 13.0},
      {:ficar, 3_600}
    ]

    defp gravados(aparelho) do
      Repo.all(
        from p in Percurso,
          where: p.aparelho_id == ^aparelho.id,
          order_by: p.inicio_em,
          select: {p.modo, p.inicio_em, p.fim_em, p.distancia_m, p.duracao_s, p.parado_s}
      )
    end

    for tamanho_do_lote <- [1, 7, 200] do
      test "gravar em lotes de #{tamanho_do_lote} dá o mesmo que refazer tudo de uma vez" do
        %{aparelho: aparelho} = grupo_fixture()
        %{leituras: leituras} = AparelhoSimulado.simular(@roteiro)

        posicoes =
          for leitura <- leituras do
            %{
              "id" => Ecto.UUID.generate(),
              "registrada_em" => DateTime.to_iso8601(leitura.em),
              "lat" => leitura.lat,
              "lon" => leitura.lon,
              "precisao_m" => leitura.precisao_m,
              "velocidade_ms" => leitura.velocidade_ms,
              "estado" => leitura.estado
            }
          end

        for lote <- Enum.chunk_every(posicoes, unquote(tamanho_do_lote)) do
          {:ok, _} = Localizacao.registrar_lote(aparelho.id, lote, ~U[2026-12-07 23:00:00Z])
        end

        daqui_a_pouco = DateTime.add(DateTime.utc_now(), 20 * 60, :second)
        Percursos.conferir(aparelho.id, daqui_a_pouco)
        lote_a_lote = gravados(aparelho)

        assert Enum.map(lote_a_lote, &elem(&1, 0)) == ~w(veiculo veiculo a_pe a_pe veiculo)
        assert Enum.all?(lote_a_lote, fn {_, _, fim_em, _, _, _} -> fim_em != nil end)

        assert Percursos.refazer(aparelho.id, daqui_a_pouco) == 5
        assert gravados(aparelho) == lote_a_lote
      end
    end
  end

  test "lote atrasado, de antes do último percurso, não mexe no que está gravado" do
    %{aparelho: aparelho} = grupo_fixture()

    ida(aparelho)
    enviar_em_lotes(aparelho, de_carro(1_860, 8_300, 0) ++ parado(2_420, 0))
    conferir_depois_de(aparelho, 7)
    antes = Repo.all(from p in Percurso, order_by: p.inicio_em)

    # Posição de antes da ida, que ficou presa na fila do aparelho.
    enviar(aparelho, [posicao(-600, 0, precisao: 40.0, velocidade: nil, estado: "parado")])

    assert Repo.all(from p in Percurso, order_by: p.inicio_em) == antes
  end

  test "traçado simplificado fica disponível para o grupo e só para ele" do
    %{aparelho: de_a, chave: chave} = grupo_fixture("A")
    %{aparelho: outro_de_a} = entrar_fixture(chave)
    %{aparelho: de_b} = grupo_fixture("B")

    ida(de_a)
    conferir_depois_de(de_a, 7)
    [{percurso, _}] = Percursos.listar(outro_de_a)

    assert {:ok, pontos} = Percursos.tracado(outro_de_a, percurso.id)
    # Linha reta: a simplificação deixa só as pontas.
    assert [[-20.25, lat_inicial], [-20.25, lat_final]] = pontos
    assert_in_delta lat_inicial, -30.5, 0.0001
    assert lat_final > lat_inicial

    assert Percursos.listar(de_b) == []
    assert {:error, :nao_encontrado} = Percursos.tracado(de_b, percurso.id)
  end

  test "conferir aparelho que saiu do grupo não faz nada" do
    assert Percursos.conferir(Ecto.UUID.generate()) == []
  end
end
