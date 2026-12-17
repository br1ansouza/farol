defmodule Farol.AvisosTest do
  use Farol.DataCase, async: true

  import Farol.AcessoFixtures

  alias Farol.Localizacao
  alias Farol.Lugares
  alias Farol.Mensagens

  # Coordenadas inventadas, no meio do Atlântico. 0,001 grau de latitude ≈ 111 m.
  @casa %{"nome" => "Casa", "lat" => -30.5, "lon" => -20.25, "raio_m" => 20}
  @trabalho %{"nome" => "Trabalho", "lat" => -30.6, "lon" => -20.25, "raio_m" => 20}
  @em_casa -30.5
  @na_rua -30.51
  @no_trabalho -30.6

  defp posicao(lat, extra) do
    Map.merge(
      %{
        "id" => Ecto.UUID.generate(),
        "registrada_em" => DateTime.utc_now() |> DateTime.to_iso8601(),
        "lat" => lat,
        "lon" => -20.25,
        "precisao_m" => 10.0,
        "estado" => "parado"
      },
      extra
    )
  end

  defp enviar(aparelho, lat, extra \\ %{}) do
    {:ok, _} = Localizacao.registrar_lote(aparelho.id, [posicao(lat, extra)])
    :ok
  end

  defp ha_horas(horas) do
    DateTime.utc_now() |> DateTime.add(-horas * 3600, :second) |> DateTime.to_iso8601()
  end

  defp avisos(aparelho), do: aparelho |> Mensagens.buscar_pendentes() |> Enum.map(& &1.texto)

  setup do
    %{aparelho: dono, chave: chave} = grupo_fixture()
    %{aparelho: outro} = entrar_fixture(chave, "Tablet")
    {:ok, _} = Lugares.criar(dono, @casa)
    {:ok, _} = Lugares.criar(dono, @trabalho)
    # A primeira posição não é chegada: o aparelho já estava em casa.
    enviar(dono, @em_casa)
    %{dono: dono, outro: outro}
  end

  test "a primeira posição dentro de um lugar não avisa ninguém", %{dono: dono, outro: outro} do
    assert avisos(outro) == []
    assert avisos(dono) == []
  end

  test "sair e chegar avisam os outros do grupo, uma vez cada, e não o próprio aparelho", %{
    dono: dono,
    outro: outro
  } do
    enviar(dono, @na_rua, %{"estado" => "em_veiculo", "velocidade_ms" => 12.0})
    enviar(dono, @na_rua, %{"estado" => "em_veiculo", "velocidade_ms" => 14.0})

    assert [%{texto: "saiu de Casa", automatica: true, de: "Primeiro"}] =
             Mensagens.buscar_pendentes(outro)

    enviar(dono, @no_trabalho, %{"estado" => "em_veiculo", "velocidade_ms" => 1.0})
    enviar(dono, @no_trabalho)
    assert avisos(outro) == ["chegou em Trabalho"]

    assert avisos(dono) == []
  end

  test "leitura ruim de quem está parado não vira saída", %{dono: dono, outro: outro} do
    enviar(dono, @na_rua)
    enviar(dono, @em_casa)

    assert avisos(outro) == []
  end

  test "passar de carro em frente a um lugar não é chegar", %{dono: dono, outro: outro} do
    enviar(dono, @na_rua, %{"estado" => "em_veiculo", "velocidade_ms" => 12.0})
    assert avisos(outro) == ["saiu de Casa"]

    enviar(dono, @no_trabalho, %{"estado" => "em_veiculo", "velocidade_ms" => 12.0})
    enviar(dono, -30.61, %{"estado" => "em_veiculo", "velocidade_ms" => 12.0})

    assert avisos(outro) == []
  end

  test "posição que subiu tarde acerta o estado sem avisar", %{dono: dono, outro: outro} do
    # O outro aparelho ficou sem rede: as posições de horas atrás sobem agora.
    enviar(outro, @em_casa, %{"registrada_em" => ha_horas(3)})
    enviar(outro, @na_rua, %{"estado" => "andando", "registrada_em" => ha_horas(1)})
    assert avisos(dono) == []

    # A saída ficou registrada, sem aviso: voltar para casa é uma chegada.
    enviar(outro, @em_casa)
    assert avisos(dono) == ["chegou em Casa"]
  end

  test "lugar criado onde o aparelho já está não gera chegada", %{dono: dono, outro: outro} do
    enviar(dono, @na_rua, %{"estado" => "andando"})
    assert avisos(outro) == ["saiu de Casa"]

    {:ok, _} = Lugares.criar(dono, %{@casa | "nome" => "Padaria", "lat" => @na_rua})
    enviar(dono, @na_rua)

    assert avisos(outro) == []
  end

  test "bateria no fim avisa uma vez, até carregar de novo", %{dono: dono, outro: outro} do
    enviar(dono, @em_casa, %{"bateria" => 11})
    assert avisos(outro) == []

    enviar(dono, @em_casa, %{"bateria" => 9})
    enviar(dono, @em_casa, %{"bateria" => 7})
    assert avisos(outro) == ["está com 9% de bateria"]
    assert avisos(dono) == []

    # Subiu um pouco e caiu de novo: ainda é a mesma descarga.
    enviar(dono, @em_casa, %{"bateria" => 15})
    enviar(dono, @em_casa, %{"bateria" => 8})
    assert avisos(outro) == []

    enviar(dono, @em_casa, %{"bateria" => 60})
    enviar(dono, @em_casa, %{"bateria" => 10})
    assert avisos(outro) == ["está com 10% de bateria"]
  end

  test "aparelho que fica entrando e saindo do lugar para de avisar o grupo", %{
    dono: dono,
    outro: outro
  } do
    for _ <- 1..10 do
      enviar(dono, @na_rua, %{"estado" => "em_veiculo", "velocidade_ms" => 12.0})
      enviar(dono, @em_casa)
    end

    assert length(avisos(outro)) == 6
  end
end
