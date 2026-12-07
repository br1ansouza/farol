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
        "raio_m" => 150
      })

    {:ok, _} =
      Lugares.criar(aparelho, %{
        "nome" => "Trabalho",
        "lat" => -30.5 + 9_000 / 111_000,
        "lon" => -20.25,
        "raio_m" => 150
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
