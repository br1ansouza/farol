defmodule Farol.CotaDePosicoesTest do
  # Mexe na configuração da aplicação: não roda junto com os outros.
  use Farol.DataCase, async: false

  alias Farol.Localizacao

  @agora ~U[2026-12-07 15:00:00.000000Z]

  setup do
    padrao = Application.fetch_env!(:farol, :cota_de_posicoes)
    on_exit(fn -> Application.put_env(:farol, :cota_de_posicoes, padrao) end)

    %{aparelho: aparelho, chave: chave} = Farol.AcessoFixtures.grupo_fixture()
    %{aparelho: outro} = Farol.AcessoFixtures.entrar_fixture(chave)
    %{aparelho: aparelho.id, outro_aparelho: outro.id}
  end

  # Coordenadas inventadas, no meio do Atlântico.
  defp lote(quantas) do
    for i <- 1..quantas do
      %{
        "id" => Ecto.UUID.generate(),
        "registrada_em" => DateTime.to_iso8601(DateTime.add(@agora, -i * 3_217, :millisecond)),
        "lat" => -30.5,
        "lon" => -20.25,
        "precisao_m" => 12.0,
        "estado" => "parado"
      }
    end
  end

  test "passou da cota de posições do dia, o lote é recusado; o outro aparelho segue", %{
    aparelho: aparelho,
    outro_aparelho: outro
  } do
    Application.put_env(:farol, :cota_de_posicoes, lotes_por_minuto: 100, por_dia: 5)

    assert {:ok, %{aceitas: 3}} = Localizacao.registrar_lote(aparelho, lote(3), @agora)
    assert {:error, :muitas_tentativas} = Localizacao.registrar_lote(aparelho, lote(3), @agora)
    assert {:ok, %{aceitas: 3}} = Localizacao.registrar_lote(outro, lote(3), @agora)
  end

  test "lotes demais no mesmo minuto são recusados, mesmo pequenos", %{
    aparelho: aparelho,
    outro_aparelho: outro
  } do
    Application.put_env(:farol, :cota_de_posicoes, lotes_por_minuto: 2, por_dia: 1_000)

    assert {:ok, _} = Localizacao.registrar_lote(aparelho, lote(1), @agora)
    assert {:ok, _} = Localizacao.registrar_lote(aparelho, lote(1), @agora)
    assert {:error, :muitas_tentativas} = Localizacao.registrar_lote(aparelho, lote(1), @agora)
    assert {:ok, _} = Localizacao.registrar_lote(outro, lote(1), @agora)
  end
end
