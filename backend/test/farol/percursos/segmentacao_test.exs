defmodule Farol.Percursos.SegmentacaoTest do
  use ExUnit.Case, async: true

  alias Farol.AparelhoSimulado
  alias Farol.Percursos.Segmentacao

  # Coordenadas inventadas, no meio do Atlântico. Tudo acontece numa linha rumo
  # ao norte: a posição de cada leitura é dita em metros a partir do começo.
  @inicio ~U[2026-12-07 12:00:00.000000Z]
  @metros_por_grau 111_195.08

  defp leitura(segundos, metros, opcoes) do
    %{
      em: DateTime.add(@inicio, round(segundos * 1000), :millisecond),
      lat: -30.5 + metros / @metros_por_grau,
      lon: -20.25 + Keyword.get(opcoes, :leste, 0) / @metros_por_grau,
      precisao_m: Keyword.get(opcoes, :precisao, 8.0),
      velocidade_ms: Keyword.get(opcoes, :velocidade),
      estado: Keyword.get(opcoes, :estado, "em_veiculo")
    }
  end

  # GPS em percurso: uma leitura a cada ~5 s, com o horário em milissegundos
  # quebrados, como o aparelho manda de verdade.
  defp de_carro(partida_s, do_metro, ate_o_metro, velocidade \\ 15.0) do
    passos = round(abs(ate_o_metro - do_metro) / (velocidade * 5))
    sentido = if ate_o_metro >= do_metro, do: 1, else: -1

    for i <- 0..passos do
      quebrado = rem(i * 337, 900) / 1000
      metros = do_metro + sentido * i * velocidade * 5
      leitura(partida_s + i * 5 + quebrado, metros, velocidade: velocidade)
    end
  end

  # Parado no lugar: o GPS segue ligado por alguns minutos, tremendo poucos metros.
  defp parado(de_s, ate_s, metros, opcoes \\ []) do
    passo = Keyword.get(opcoes, :passo, 5)

    for {s, i} <- Enum.with_index(Enum.to_list(de_s..ate_s//passo)) do
      leitura(s + 0.4, metros + rem(i, 3) * 2, velocidade: 0.0, leste: rem(i, 2) * 3)
    end
  end

  # A pé: leitura de rede por minuto, sem velocidade, a 1,3 m/s.
  defp a_pe(partida_s, do_metro, minutos, opcoes \\ []) do
    por_minuto = Keyword.get(opcoes, :por_minuto, 80)

    for i <- 0..minutos do
      leitura(partida_s + i * 60 + 0.25, do_metro + i * por_minuto,
        precisao: 35.0,
        estado: "andando"
      )
    end
  end

  # `ate_s`: até quando, em segundos desde o começo, não chegou mais nada.
  defp separar(leituras, ate_s) do
    leituras
    |> Enum.sort_by(& &1.em, DateTime)
    |> Segmentacao.separar(DateTime.add(@inicio, ate_s, :second))
  end

  defp segundos(instante), do: DateTime.diff(instante, @inicio, :millisecond) / 1000

  describe "leituras coladas" do
    # O aparelho lê no máximo a cada 3 s. Quem manda milhares de posições dentro
    # do mesmo minuto não pode fazer a conta custar o quadrado do que mandou.
    test "vinte mil posições em cinco minutos no mesmo lugar não travam a conta" do
      leituras = for i <- 0..19_999, do: leitura(i * 0.015, rem(i, 7), velocidade: 0.0)

      {micros, viagens} = :timer.tc(fn -> separar(leituras, 300) end)

      assert viagens == []
      assert micros < 2_000_000
    end

    test "não mudam a viagem: a mesma rota com uma leitura repetida a cada ponto dá o mesmo resultado" do
      rota = de_carro(0, 0, 9_000) ++ parado(605, 840, 9_000)
      eco = Enum.map(rota, &%{&1 | em: DateTime.add(&1.em, 200, :millisecond)})

      assert separar(rota ++ eco, 1_300) == separar(rota, 1_300)
    end
  end

  describe "uma viagem" do
    test "termina quando o aparelho fica dez minutos no lugar, e a hora é a da chegada" do
      # 9 km em dez minutos, depois quatro minutos de GPS parado e mais nada.
      leituras = de_carro(0, 0, 9_000) ++ parado(605, 840, 9_000)

      assert [viagem] = separar(leituras, 1_300)
      assert viagem.modo == "veiculo"
      assert_in_delta segundos(viagem.inicio_em), 0, 1
      assert_in_delta segundos(viagem.fim_em), 600, 6
      assert_in_delta viagem.duracao_s, 600, 6
      assert_in_delta viagem.distancia_m, 9_000, 50
      assert_in_delta viagem.velocidade_media_ms, 15.0, 0.3
      assert_in_delta viagem.velocidade_maxima_ms, 15.0, 0.1
    end

    test "segue em andamento enquanto a parada não completa dez minutos" do
      leituras = de_carro(0, 0, 9_000) ++ parado(605, 840, 9_000)

      # Chegou há sete minutos (leituras até 14:00, mais três de silêncio).
      assert [viagem] = separar(leituras, 1_020)
      assert viagem.fim_em == nil
      assert_in_delta viagem.distancia_m, 9_000, 50
    end

    test "parada curta no caminho não corta a viagem e conta como tempo parado" do
      # Seis minutos no posto: quatro com o GPS ligado, depois o aparelho se dá por
      # parado e só volta a registrar quando já está 600 m adiante.
      leituras =
        de_carro(0, 0, 6_000) ++
          parado(405, 640, 6_000) ++
          de_carro(800, 6_600, 12_000)

      assert [viagem] = separar(leituras, 3_000)
      assert_in_delta viagem.distancia_m, 12_000, 60
      assert_in_delta viagem.duracao_s, 1_160, 10
      assert_in_delta viagem.parado_s, 240, 15
    end

    test "falha de coleta no meio do caminho não corta a viagem" do
      # Doze minutos sem leitura nenhuma, e o aparelho reaparece 6 km adiante.
      leituras = de_carro(0, 0, 3_000) ++ de_carro(920, 9_000, 12_000)

      assert [viagem] = separar(leituras, 3_000)
      assert_in_delta viagem.distancia_m, 12_000, 60
      assert_in_delta viagem.duracao_s, 1_120, 10
    end

    test "um pico isolado de velocidade não vira a máxima" do
      viagem = de_carro(0, 0, 9_000)
      com_pico = List.update_at(viagem, 20, &%{&1 | velocidade_ms: 90.0})

      assert [viagem] = separar(com_pico ++ parado(605, 840, 9_000), 1_300)
      # (15 + 90 + 15) / 3 = 40: o pico entra na janela, mas sozinho não vale 90.
      assert_in_delta viagem.velocidade_maxima_ms, 40.0, 0.1
    end

    test "uma posição absurda no meio do caminho não entra na distância" do
      viagem = de_carro(0, 0, 9_000)
      torta = List.update_at(viagem, 30, &%{&1 | lon: &1.lon + 0.05})

      assert [viagem] = separar(torta ++ parado(605, 840, 9_000), 1_300)
      assert_in_delta viagem.distancia_m, 9_000, 50
    end

    test "não depende do estado que o aparelho informa" do
      # O aparelho diz "parado" a viagem inteira e "em veículo" durante a parada.
      viagem = Enum.map(de_carro(0, 0, 9_000), &%{&1 | estado: "parado"})

      assert [viagem] = separar(viagem ++ parado(605, 840, 9_000), 1_300)
      assert_in_delta viagem.distancia_m, 9_000, 50
      assert_in_delta viagem.duracao_s, 600, 6
    end
  end

  describe "ida e volta" do
    test "ficar mais de dez minutos no lugar faz da volta outra viagem" do
      # Vai, fica vinte minutos e volta. Parado, o aparelho desliga o GPS aos
      # quatro minutos e a volta só começa a ser registrada 700 m depois.
      leituras =
        de_carro(0, 0, 9_000) ++
          parado(605, 840, 9_000) ++
          de_carro(1_860, 8_300, 0) ++
          parado(2_420, 2_660, 0)

      assert [ida, volta] = separar(leituras, 3_300)

      assert_in_delta ida.distancia_m, 9_000, 50
      assert_in_delta ida.duracao_s, 600, 6
      assert_in_delta segundos(ida.fim_em), 600, 6

      # A volta conta desde onde o aparelho estava parado, e não desde a primeira
      # leitura, 700 m adiante: a partida é estimada pelo ritmo do começo.
      assert_in_delta volta.distancia_m, 9_000, 60
      assert_in_delta segundos(volta.inicio_em), 1_813, 8
      assert_in_delta segundos(volta.fim_em), 2_415, 8
      assert DateTime.compare(volta.inicio_em, ida.fim_em) == :gt
      assert DateTime.compare(volta.origem_em, ida.fim_em) != :gt
    end

    test "andar pelo lugar, com o aparelho dizendo que está em veículo, ainda é parada" do
      # Quarenta minutos dentro de um mercado: o GPS nunca fica quieto e o
      # aparelho não chega a se dar por parado.
      mercado =
        for i <- 0..480 do
          leitura(605 + i * 5 + 0.3, 9_000 + rem(i * 7, 90),
            velocidade: 1.0,
            leste: rem(i * 13, 80)
          )
        end

      leituras = de_carro(0, 0, 9_000) ++ mercado ++ de_carro(3_010, 9_000, 0)

      assert [ida, volta] = separar(leituras, 3_620)
      assert_in_delta ida.distancia_m, 9_000, 120
      assert_in_delta volta.distancia_m, 9_000, 120
      assert volta.fim_em == nil
    end

    test "o percurso começa na parada, mesmo com a primeira leitura longe dela" do
      # Horas em casa com uma leitura de rede de vez em quando; a cerca só avisa a
      # saída com o aparelho já a 1,2 km.
      em_casa =
        for i <- 0..6,
            do: leitura(i * 1_800 + 0.7, rem(i, 2) * 20, precisao: 40.0, estado: "parado")

      leituras = em_casa ++ de_carro(11_000, 1_200, 9_000) ++ parado(11_525, 11_760, 9_000)

      assert [viagem] = separar(leituras, 12_400)
      assert_in_delta viagem.distancia_m, 9_000, 60
      # 1,2 km a 15 m/s: saiu uns 80 s antes da primeira leitura.
      assert_in_delta segundos(viagem.inicio_em), 10_920, 5
      assert_in_delta viagem.saida.lat, -30.5, 0.0003
      assert DateTime.compare(viagem.origem_em, @inicio) != :lt
      assert segundos(viagem.origem_em) < 1
    end
  end

  describe "a pé" do
    test "caminhada entre duas paradas vira percurso a pé, com a pausa no caminho" do
      # Dez minutos andando, cinco parado numa esquina sem leitura nova, mais dez.
      leituras = a_pe(0, 0, 10) ++ a_pe(900, 800, 10) ++ parado(1_510, 1_750, 1_600, passo: 60)

      assert [viagem] = separar(leituras, 2_300)
      assert viagem.modo == "a_pe"
      assert_in_delta viagem.distancia_m, 1_600, 30
      assert_in_delta viagem.duracao_s, 1_500, 15
      assert_in_delta viagem.parado_s, 300, 5
      assert viagem.velocidade_maxima_ms == nil
    end

    test "ida a pé até a esquina não é percurso" do
      leituras = a_pe(0, 0, 3) ++ parado(240, 480, 240, passo: 60)

      assert [] = separar(leituras, 1_200)
    end

    test "trajeto rápido sem velocidade informada entra como veículo" do
      # Ônibus que o aparelho não reconheceu: leituras de rede a 10 m/s.
      leituras = a_pe(0, 0, 10, por_minuto: 600) ++ parado(660, 900, 6_000, passo: 60)

      assert [viagem] = separar(leituras, 1_500)
      assert viagem.modo == "veiculo"
      assert viagem.velocidade_maxima_ms == nil
    end

    test "trânsito lento que o aparelho reconheceu como veículo não vira caminhada" do
      # Vinte minutos a 2,5 m/s de média, com arrancadas de quinze segundos a 5 m/s.
      lento =
        for i <- 0..240 do
          leitura(i * 5 + 0.2, i * 12.5, velocidade: if(rem(i, 8) < 3, do: 5.0, else: 1.0))
        end

      assert [viagem] = separar(lento ++ parado(1_205, 1_440, 3_000), 1_900)
      assert viagem.modo == "veiculo"
    end
  end

  describe "o que não é viagem" do
    test "aparelho parado com leituras que tremem em volta do lugar" do
      # Um dia em casa: leitura de rede a cada meia hora, até 90 m para os lados,
      # e uma delas 400 m fora.
      em_casa =
        for i <- 0..40 do
          fora = if i == 17, do: 400, else: rem(i * 37, 90)
          leitura(i * 1_800 + 0.5, fora, precisao: 60.0, estado: "parado", leste: rem(i * 53, 90))
        end

      assert [] = separar(em_casa, 40 * 1_800 + 700)
    end

    test "manobra curta de carro" do
      leituras = parado(0, 600, 0) ++ de_carro(700, 150, 420, 6.0) ++ parado(760, 1_400, 420)

      assert [] = separar(leituras, 2_000)
    end

    test "sem leitura nenhuma" do
      assert [] = Segmentacao.separar([], @inicio)
    end
  end

  describe "o que chega depois" do
    test "parada dada pelo silêncio é desfeita se o aparelho seguia viagem" do
      # O aparelho ficou sem rede no meio do caminho: para o servidor, silêncio.
      antes = de_carro(0, 0, 4_500)
      assert [cortada] = separar(antes, 300 + 700)
      assert cortada.fim_em != nil
      assert_in_delta cortada.distancia_m, 4_500, 50

      # A fila sobe depois: ele nunca parou.
      depois = de_carro(305, 4_575, 9_000) ++ parado(605, 840, 9_000)
      assert [inteira] = separar(antes ++ depois, 1_300)
      assert_in_delta inteira.distancia_m, 9_000, 50
      assert inteira.origem_em == cortada.origem_em
    end

    test "as mesmas leituras a partir da parada de origem dão de novo a mesma viagem" do
      leituras =
        (de_carro(0, 0, 9_000) ++
           parado(605, 840, 9_000) ++
           de_carro(1_860, 8_300, 0) ++
           parado(2_420, 2_660, 0))
        |> Enum.sort_by(& &1.em, DateTime)

      assert [_ida, volta] = separar(leituras, 3_300)

      janela = Enum.filter(leituras, &(DateTime.compare(&1.em, volta.origem_em) != :lt))
      assert [de_novo] = separar(janela, 3_300)
      assert de_novo == volta
    end
  end

  describe "um dia inteiro, como o aparelho coleta" do
    @roteiro [
      {:ficar, 2 * 3_600},
      # Ida ao trabalho, 45 minutos lá, volta.
      {:dirigir, 12_000, 13.0},
      {:ficar, 45 * 60},
      {:dirigir, -12_000, 13.0},
      {:ficar, 30 * 60},
      # A pé até a padaria, 15 minutos lá, volta.
      {:andar, 900, 1.3},
      {:ficar, 15 * 60},
      {:andar, -900, 1.3},
      {:ficar, 3_600},
      # Uma viagem só, com seis minutos de posto no meio.
      {:dirigir, 5_000, 13.0},
      {:ficar, 6 * 60},
      {:dirigir, 5_000, 13.0},
      {:ficar, 3_600}
    ]

    for semente <- 1..5 do
      test "ida, volta, caminhada e parada no posto viram cinco viagens (semente #{semente})" do
        %{leituras: leituras, deslocamentos: reais} =
          AparelhoSimulado.simular(@roteiro, unquote(semente))

        ate = DateTime.add(List.last(leituras).em, 20 * 60, :second)

        viagens = Segmentacao.separar(leituras, ate)
        assert Enum.map(viagens, & &1.modo) == ["veiculo", "veiculo", "a_pe", "a_pe", "veiculo"]

        [ida, volta, a_padaria, da_padaria, primeira_perna, segunda_perna] = reais

        esperadas = [
          ida,
          volta,
          a_padaria,
          da_padaria,
          %{de_s: primeira_perna.de_s, ate_s: segunda_perna.ate_s, metros: 10_000}
        ]

        for {viagem, real} <- Enum.zip(viagens, esperadas) do
          desde = &DateTime.diff(&1, AparelhoSimulado.inicio())
          # Distância a 6% do real; partida e chegada a três minutos do real.
          assert_in_delta viagem.distancia_m, real.metros, real.metros * 0.06 + 60
          assert_in_delta desde.(viagem.inicio_em), real.de_s, 180
          assert_in_delta desde.(viagem.fim_em), real.ate_s, 180
        end
      end
    end
  end
end
