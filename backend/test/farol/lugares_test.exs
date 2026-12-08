defmodule Farol.LugaresTest do
  use Farol.DataCase, async: true

  import Farol.AcessoFixtures

  alias Farol.Acesso
  alias Farol.Localizacao
  alias Farol.Lugares

  # Coordenadas inventadas, no meio do Atlântico. 0,001 grau de latitude ≈ 111 m.
  @casa %{"nome" => "Casa 🏠", "lat" => -30.5, "lon" => -20.25, "raio_m" => 20}

  defp posicao(lat, extra \\ %{}) do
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

  defp lugar_de(aparelho) do
    [%{lugar: lugar}] = Enum.filter(Acesso.grupo_de(aparelho).aparelhos, &(&1.id == aparelho.id))
    lugar && lugar.nome
  end

  test "cria, lista, atualiza e remove lugares do grupo" do
    %{aparelho: aparelho} = grupo_fixture()

    assert {:ok, casa} = Lugares.criar(aparelho, @casa)
    assert [%{nome: "Casa 🏠", raio_m: 20}] = Lugares.listar(aparelho)

    assert {:ok, %{nome: "Lar", raio_m: 15}} =
             Lugares.atualizar(aparelho, casa.id, %{@casa | "nome" => "Lar", "raio_m" => 15})

    assert :ok = Lugares.remover(aparelho, casa.id)
    assert Lugares.listar(aparelho) == []
  end

  test "recusa coordenada, raio e nome inválidos" do
    %{aparelho: aparelho} = grupo_fixture()

    assert {:error, :invalido} = Lugares.criar(aparelho, %{@casa | "lat" => 91})
    assert {:error, :invalido} = Lugares.criar(aparelho, %{@casa | "raio_m" => 5})
    assert {:error, :invalido} = Lugares.criar(aparelho, %{@casa | "raio_m" => 41})
    assert {:ok, %{raio_m: 40}} = Lugares.criar(aparelho, %{@casa | "raio_m" => 40})
    assert {:error, :invalido} = Lugares.criar(aparelho, %{@casa | "nome" => ""})
    assert {:error, :invalido} = Lugares.criar(aparelho, %{"nome" => "X"})
  end

  test "um grupo não vê, não edita e não remove lugar de outro" do
    %{aparelho: de_a} = grupo_fixture("A")
    %{aparelho: de_b} = grupo_fixture("B")
    {:ok, casa_de_b} = Lugares.criar(de_b, @casa)

    assert Lugares.listar(de_a) == []
    assert {:error, :nao_encontrado} = Lugares.atualizar(de_a, casa_de_b.id, @casa)
    assert {:error, :nao_encontrado} = Lugares.remover(de_a, casa_de_b.id)
    assert [_] = Lugares.listar(de_b)
  end

  test "o estado do aparelho diz em que lugar ele está" do
    %{aparelho: aparelho} = grupo_fixture()
    {:ok, _} = Lugares.criar(aparelho, @casa)

    {:ok, _} = Localizacao.registrar_lote(aparelho.id, [posicao(-30.5001)])
    assert lugar_de(aparelho) == "Casa 🏠"

    depois = DateTime.utc_now() |> DateTime.add(5, :second) |> DateTime.to_iso8601()

    {:ok, _} =
      Localizacao.registrar_lote(aparelho.id, [posicao(-30.51, %{"registrada_em" => depois})])

    assert lugar_de(aparelho) == nil
  end

  test "o relógio do estado só zera quando muda o estado ou o lugar" do
    %{aparelho: aparelho} = grupo_fixture()
    {:ok, _} = Lugares.criar(aparelho, @casa)
    inicio = DateTime.add(DateTime.utc_now(), -3600, :second)
    em = fn segundos -> inicio |> DateTime.add(segundos, :second) |> DateTime.to_iso8601() end
    desde = fn -> hd(Acesso.grupo_de(aparelho).aparelhos).estado_desde end

    {:ok, _} =
      Localizacao.registrar_lote(aparelho.id, [posicao(-30.5, %{"registrada_em" => em.(0)})])

    chegada = desde.()

    # Continua parado em casa: o relógio não mexe.
    {:ok, _} =
      Localizacao.registrar_lote(aparelho.id, [posicao(-30.5001, %{"registrada_em" => em.(600)})])

    assert desde.() == chegada

    # Saiu de casa: zera.
    {:ok, _} =
      Localizacao.registrar_lote(aparelho.id, [posicao(-30.52, %{"registrada_em" => em.(1200)})])

    assert DateTime.diff(desde.(), chegada) == 1200

    # Mesmo lugar nenhum, mas agora em veículo: zera de novo.
    em_veiculo = posicao(-30.53, %{"registrada_em" => em.(1800), "estado" => "em_veiculo"})
    {:ok, _} = Localizacao.registrar_lote(aparelho.id, [em_veiculo])
    assert DateTime.diff(desde.(), chegada) == 1800
  end

  test "leitura imprecisa perto do lugar ainda conta como dentro; longe, não" do
    %{aparelho: aparelho} = grupo_fixture()
    {:ok, _} = Lugares.criar(aparelho, @casa)
    em = fn s -> DateTime.utc_now() |> DateTime.add(s, :second) |> DateTime.to_iso8601() end

    # 33 m do centro, raio de 20 m: fora com leitura precisa, dentro com margem de 25 m.
    perto = fn precisao, s ->
      posicao(-30.5003, %{"precisao_m" => precisao, "registrada_em" => em.(s)})
    end

    {:ok, _} = Localizacao.registrar_lote(aparelho.id, [perto.(5.0, -30)])
    assert lugar_de(aparelho) == nil

    {:ok, _} = Localizacao.registrar_lote(aparelho.id, [perto.(25.0, -20)])
    assert lugar_de(aparelho) == "Casa 🏠"

    # A tolerância tem teto: leitura muito ruim a 110 m não vira "em casa".
    longe = posicao(-30.501, %{"precisao_m" => 90.0, "registrada_em" => em.(-10)})
    {:ok, _} = Localizacao.registrar_lote(aparelho.id, [longe])
    assert lugar_de(aparelho) == nil
  end

  test "lugar de outro grupo no mesmo ponto não aparece no estado" do
    %{aparelho: de_a} = grupo_fixture("A")
    %{aparelho: de_b} = grupo_fixture("B")
    {:ok, _} = Lugares.criar(de_b, @casa)

    {:ok, _} = Localizacao.registrar_lote(de_a.id, [posicao(-30.5)])

    assert lugar_de(de_a) == nil
  end

  test "com dois lugares no mesmo ponto vence o de menor raio" do
    %{aparelho: aparelho} = grupo_fixture()
    {:ok, _} = Lugares.criar(aparelho, %{@casa | "nome" => "Quintal", "raio_m" => 20})
    {:ok, _} = Lugares.criar(aparelho, %{@casa | "raio_m" => 10})

    {:ok, _} = Localizacao.registrar_lote(aparelho.id, [posicao(-30.5)])

    assert lugar_de(aparelho) == "Casa 🏠"
  end

  test "criar um lugar onde o aparelho já está atualiza o estado na hora" do
    %{aparelho: aparelho} = grupo_fixture()
    {:ok, _} = Localizacao.registrar_lote(aparelho.id, [posicao(-30.5)])
    assert lugar_de(aparelho) == nil

    {:ok, _} = Lugares.criar(aparelho, @casa)

    assert lugar_de(aparelho) == "Casa 🏠"
  end
end
