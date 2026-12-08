defmodule Farol.PermanenciaTest do
  use Farol.DataCase, async: true

  import Ecto.Query
  import Farol.AcessoFixtures

  alias Farol.Acesso
  alias Farol.Acesso.Aparelho
  alias Farol.Localizacao
  alias Farol.Lugares
  alias Farol.Mensagens

  # Coordenadas inventadas, no meio do Atlântico.
  @casa %{"nome" => "Casa", "lat" => -30.5, "lon" => -20.25, "raio_m" => 20}

  defp posicao(lat, estado \\ "parado") do
    %{
      "id" => Ecto.UUID.generate(),
      "registrada_em" => DateTime.utc_now() |> DateTime.to_iso8601(),
      "lat" => lat,
      "lon" => -20.25,
      "precisao_m" => 10.0,
      "estado" => estado
    }
  end

  defp aparelho_novo(nome) do
    {_privada, publica} = nova_chave_de_aparelho()
    %{"nome" => nome, "chave_publica" => publica}
  end

  defp ha_dias(aparelho, dias) do
    desde = DateTime.add(DateTime.utc_now(), -dias * 86_400 - 60, :second)
    Repo.update_all(from(a in Aparelho, where: a.id == ^aparelho.id), set: [lugar_desde: desde])
  end

  defp textos(aparelho), do: aparelho |> Mensagens.buscar_pendentes() |> Enum.map(& &1.texto)

  setup do
    %{aparelho: dono, chave: chave} = grupo_fixture()
    {:ok, %{aparelho: outro}} = Acesso.entrar(chave, aparelho_novo("Tablet"), ip())
    {:ok, _} = Lugares.criar(dono, @casa)
    {:ok, _} = Localizacao.registrar_lote(dono.id, [posicao(-30.5)])
    %{dono: dono, outro: outro}
  end

  test "avisa o grupo inteiro aos 7, 14 e 30 dias, uma vez cada, e para", %{
    dono: dono,
    outro: outro
  } do
    assert textos(outro) == []

    ha_dias(dono, 6)
    {:ok, _} = Localizacao.registrar_lote(dono.id, [posicao(-30.5)])
    assert textos(outro) == []

    ha_dias(dono, 7)
    {:ok, _} = Localizacao.registrar_lote(dono.id, [posicao(-30.5)])
    {:ok, _} = Localizacao.registrar_lote(dono.id, [posicao(-30.5)])

    # O aviso automático conta como recado esperando, para o fluxo avisar o aparelho.
    assert Mensagens.ha_pendentes?(outro)

    assert [%{texto: "não sai de Casa há 7 dias", automatica: true, de: "Primeiro"}] =
             Mensagens.buscar_pendentes(outro)

    # O próprio aparelho também recebe.
    assert textos(dono) == ["não sai de Casa há 7 dias"]

    ha_dias(dono, 15)
    {:ok, _} = Localizacao.registrar_lote(dono.id, [posicao(-30.5)])
    assert textos(outro) == ["não sai de Casa há 14 dias"]

    ha_dias(dono, 31)
    {:ok, _} = Localizacao.registrar_lote(dono.id, [posicao(-30.5)])
    assert textos(outro) == ["não sai de Casa há 30 dias"]

    ha_dias(dono, 90)
    {:ok, _} = Localizacao.registrar_lote(dono.id, [posicao(-30.5)])
    assert textos(outro) == []
  end

  test "andar dentro do lugar não zera a contagem; sair zera", %{dono: dono, outro: outro} do
    ha_dias(dono, 7)
    {:ok, _} = Localizacao.registrar_lote(dono.id, [posicao(-30.5, "andando")])
    assert textos(outro) == ["não sai de Casa há 7 dias"]

    # Saiu (1 km) e voltou: a contagem recomeça do zero.
    {:ok, _} = Localizacao.registrar_lote(dono.id, [posicao(-30.51)])
    {:ok, _} = Localizacao.registrar_lote(dono.id, [posicao(-30.5)])

    assert %{permanencia_avisada_dias: 0, lugar_desde: desde} = Repo.get!(Aparelho, dono.id)
    assert DateTime.diff(DateTime.utc_now(), desde, :second) < 60
    assert textos(outro) == []
  end
end
