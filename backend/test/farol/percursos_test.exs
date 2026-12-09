defmodule Farol.PercursosTest do
  use Farol.DataCase, async: true

  import Farol.AcessoFixtures

  alias Farol.Localizacao
  alias Farol.Lugares
  alias Farol.Percursos

  # Coordenadas inventadas, no meio do Atlântico. 0,001 grau de latitude ≈ 111 m.
  @inicio ~U[2026-12-07 12:00:00.000000Z]
  @agora ~U[2026-12-07 14:00:00.000000Z]

  defp posicao(segundos, metros_ao_norte, estado, velocidade) do
    %{
      "id" => Ecto.UUID.generate(),
      "registrada_em" => @inicio |> DateTime.add(segundos, :second) |> DateTime.to_iso8601(),
      "lat" => -30.5 + metros_ao_norte / 111_000,
      "lon" => -20.25,
      "precisao_m" => 8.0,
      "velocidade_ms" => velocidade,
      "estado" => estado
    }
  end

  # Dez minutos a 15 m/s rumo ao norte: 9 km, uma leitura a cada 10 s.
  defp viagem(partida_s \\ 0, do_metro \\ 0) do
    for i <- 0..60, do: posicao(partida_s + i * 10, do_metro + i * 150, "em_veiculo", 15.0)
  end

  defp enviar(aparelho, posicoes) do
    {:ok, _} = Localizacao.registrar_lote(aparelho.id, posicoes, @agora)
  end

  test "detecta início e fim sozinho e calcula os números do percurso" do
    %{aparelho: aparelho} = grupo_fixture()

    {:ok, _} =
      Lugares.criar(aparelho, %{
        "nome" => "Casa",
        "lat" => -30.5,
        "lon" => -20.25,
        "raio_m" => 20
      })

    {:ok, _} =
      Lugares.criar(aparelho, %{
        "nome" => "Trabalho",
        "lat" => -30.5 + 9_000 / 111_000,
        "lon" => -20.25,
        "raio_m" => 20
      })

    enviar(aparelho, viagem())
    assert Percursos.listar(aparelho) == []

    enviar(aparelho, [posicao(900, 9_000, "parado", 0.0)])

    assert [{percurso, "Primeiro"}] = Percursos.listar(aparelho)
    assert percurso.origem == "Casa"
    assert percurso.destino == "Trabalho"
    assert percurso.duracao_s == 600
    assert_in_delta percurso.distancia_m, 9_000, 100
    assert_in_delta percurso.velocidade_media_ms, 15.0, 0.3
    assert_in_delta percurso.velocidade_maxima_ms, 15.0, 0.1
    assert DateTime.compare(percurso.inicio_em, @inicio) == :eq
  end

  test "um pico isolado de velocidade não vira a máxima" do
    %{aparelho: aparelho} = grupo_fixture()
    [primeira | resto] = viagem()
    com_pico = [primeira | List.update_at(resto, 20, &Map.put(&1, "velocidade_ms", 90.0))]

    enviar(aparelho, com_pico ++ [posicao(900, 9_000, "parado", 0.0)])

    assert [{percurso, _}] = Percursos.listar(aparelho)
    # (15 + 90 + 15) / 3 = 40: o pico entra na janela, mas sozinho não vale 90.
    assert_in_delta percurso.velocidade_maxima_ms, 40.0, 0.1
  end

  test "deslocamento curto ou lento não é percurso" do
    %{aparelho: aparelho} = grupo_fixture()

    curto = for i <- 0..10, do: posicao(i * 10, i * 30, "em_veiculo", 8.0)
    enviar(aparelho, curto ++ [posicao(200, 300, "parado", 0.0)])

    lento = for i <- 0..100, do: posicao(1_000 + i * 10, 1_000 + i * 20, "em_veiculo", 2.0)
    enviar(aparelho, lento ++ [posicao(2_100, 3_000, "parado", 0.0)])

    assert Percursos.listar(aparelho) == []
  end

  test "lotes em pedaços dão o mesmo percurso, e reenviar não duplica" do
    %{aparelho: aparelho} = grupo_fixture()
    {primeira_metade, segunda_metade} = Enum.split(viagem(), 30)
    fim = posicao(900, 9_000, "parado", 0.0)

    enviar(aparelho, primeira_metade)
    enviar(aparelho, segunda_metade)
    enviar(aparelho, [fim])
    enviar(aparelho, segunda_metade ++ [fim])

    assert [{percurso, _}] = Percursos.listar(aparelho)
    assert percurso.duracao_s == 600
  end

  test "muito tempo sem notícia encerra o percurso onde ele parou" do
    %{aparelho: aparelho} = grupo_fixture()

    enviar(aparelho, viagem())
    enviar(aparelho, viagem(3_600, 9_000) ++ [posicao(4_300, 18_000, "parado", 0.0)])

    assert [{segundo, _}, {primeiro, _}] = Percursos.listar(aparelho)
    assert primeiro.duracao_s == 600
    assert segundo.duracao_s == 600
  end

  # Caminhada: uma leitura de rede por minuto, sem velocidade, a 1,3 m/s.
  defp caminhada(partida_s, do_metro, minutos) do
    for i <- 0..minutos do
      posicao(partida_s + i * 60, do_metro + i * 80, "andando", nil)
      |> Map.put("precisao_m", 35.0)
    end
  end

  test "caminhada vira percurso a pé, com o tempo parado no meio" do
    %{aparelho: aparelho} = grupo_fixture()

    # Dez minutos andando, cinco parado numa esquina sem leitura nova, mais dez andando.
    ida = caminhada(0, 0, 10)
    volta = caminhada(900, 800, 10)
    enviar(aparelho, ida ++ volta ++ [posicao(1_700, 1_600, "parado", 0.0)])

    assert [{percurso, _}] = Percursos.listar(aparelho)
    assert percurso.modo == "a_pe"
    assert percurso.duracao_s == 1_500
    assert_in_delta percurso.distancia_m, 1_600, 30
    assert percurso.parado_s == 300
    assert_in_delta percurso.velocidade_media_ms, 1.07, 0.05
    assert percurso.velocidade_maxima_ms == nil
  end

  test "ida a pé até a esquina não é percurso" do
    %{aparelho: aparelho} = grupo_fixture()

    enviar(aparelho, caminhada(0, 0, 3) ++ [posicao(300, 240, "parado", 0.0)])

    assert Percursos.listar(aparelho) == []
  end

  test "os minutos como andando antes de reconhecer o veículo entram no percurso de veículo" do
    %{aparelho: aparelho} = grupo_fixture()

    # Saiu da cerca de carro: duas leituras de rede a 15 m/s antes de o GPS ligar.
    comeco =
      for i <- 0..1 do
        posicao(i * 60, i * 900, "andando", nil) |> Map.put("precisao_m", 35.0)
      end

    enviar(aparelho, comeco ++ viagem(120, 1_800) ++ [posicao(1_000, 10_800, "parado", 0.0)])

    assert [{percurso, _}] = Percursos.listar(aparelho)
    assert percurso.modo == "veiculo"
    assert DateTime.compare(percurso.inicio_em, @inicio) == :eq
    assert percurso.duracao_s == 720
    assert_in_delta percurso.distancia_m, 10_800, 100
  end

  test "caminhada seguida de veículo são dois percursos" do
    %{aparelho: aparelho} = grupo_fixture()

    enviar(
      aparelho,
      caminhada(0, 0, 10) ++ viagem(660, 800) ++ [posicao(1_500, 9_800, "parado", 0.0)]
    )

    assert [{de_carro, _}, {a_pe, _}] = Percursos.listar(aparelho)
    assert a_pe.modo == "a_pe"
    assert a_pe.duracao_s == 600
    assert de_carro.modo == "veiculo"
    assert de_carro.duracao_s == 600
  end

  test "descer do veículo e seguir a pé fecha um e abre o outro" do
    %{aparelho: aparelho} = grupo_fixture()

    enviar(
      aparelho,
      viagem() ++ caminhada(660, 9_000, 10) ++ [posicao(1_400, 9_800, "parado", 0.0)]
    )

    assert [{a_pe, _}, {de_carro, _}] = Percursos.listar(aparelho)
    assert de_carro.modo == "veiculo"
    assert a_pe.modo == "a_pe"
    assert_in_delta a_pe.distancia_m, 800, 20
  end

  test "trajeto rápido que o aparelho marcou como andando entra como veículo" do
    %{aparelho: aparelho} = grupo_fixture()

    # Ônibus que o aparelho não reconheceu: leituras de rede a 10 m/s por dez minutos.
    rapido =
      for i <- 0..10 do
        posicao(i * 60, i * 600, "andando", nil) |> Map.put("precisao_m", 35.0)
      end

    enviar(aparelho, rapido ++ [posicao(700, 6_000, "parado", 0.0)])

    assert [{percurso, _}] = Percursos.listar(aparelho)
    assert percurso.modo == "veiculo"
    assert percurso.velocidade_maxima_ms == nil
  end

  test "traçado simplificado fica disponível para o grupo e só para ele" do
    %{aparelho: de_a, chave: chave} = grupo_fixture("A")
    %{aparelho: outro_de_a} = entrar_fixture(chave)
    %{aparelho: de_b} = grupo_fixture("B")

    enviar(de_a, viagem() ++ [posicao(900, 9_000, "parado", 0.0)])
    [{percurso, _}] = Percursos.listar(outro_de_a)

    assert {:ok, pontos} = Percursos.tracado(outro_de_a, percurso.id)
    # Linha reta: a simplificação deixa só as pontas.
    assert [[-20.25, lat_inicial], [-20.25, lat_final]] = pontos
    assert_in_delta lat_inicial, -30.5, 0.0001
    assert lat_final > lat_inicial

    assert Percursos.listar(de_b) == []
    assert {:error, :nao_encontrado} = Percursos.tracado(de_b, percurso.id)
  end
end
