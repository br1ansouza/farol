defmodule Farol.LocalizacaoTest do
  use Farol.DataCase, async: true

  import Ecto.Query

  alias Farol.Localizacao
  alias Farol.Localizacao.Posicao

  @agora ~U[2026-12-07 15:00:00.000000Z]
  @aparelho "0b8f6c1e-3a55-4f0e-9d0a-5d2f6f1f7a10"
  @outro_aparelho "7a1d3f52-9c4b-4e6a-8f7d-2b6c9e0a4d33"

  # Coordenadas inventadas, no meio do Atlântico.
  defp posicao(extra \\ %{}) do
    Map.merge(
      %{
        "id" => Ecto.UUID.generate(),
        "registrada_em" => "2026-12-07T14:59:30Z",
        "lat" => -30.5,
        "lon" => -20.25,
        "precisao_m" => 12.0,
        "velocidade_ms" => 13.4,
        "rumo_graus" => 90.0,
        "estado" => "em_veiculo",
        "bateria" => 81
      },
      extra
    )
  end

  defp gravadas(aparelho), do: Repo.all(from p in Posicao, where: p.aparelho_id == ^aparelho)

  test "grava o lote e associa ao aparelho informado" do
    assert {:ok, %{aceitas: 2, rejeitadas: 0}} =
             Localizacao.registrar_lote(@aparelho, [posicao(), posicao()], @agora)

    assert [%Posicao{lat: -30.5, lon: -20.25, estado: "em_veiculo"} | _] = gravadas(@aparelho)
    assert gravadas(@outro_aparelho) == []
  end

  test "reenviar a mesma posição não duplica" do
    repetida = posicao()

    assert {:ok, %{aceitas: 1}} = Localizacao.registrar_lote(@aparelho, [repetida], @agora)

    assert {:ok, %{aceitas: 2}} =
             Localizacao.registrar_lote(@aparelho, [repetida, repetida, posicao()], @agora)

    assert length(gravadas(@aparelho)) == 2
  end

  test "descarta o absurdo sem perder o resto do lote" do
    lote = [
      posicao(),
      posicao(%{"lat" => 91}),
      posicao(%{"lon" => -181}),
      posicao(%{"precisao_m" => 5_000}),
      posicao(%{"velocidade_ms" => 400}),
      posicao(%{"estado" => "voando"}),
      posicao(%{"registrada_em" => "2026-12-07T15:10:00Z"}),
      posicao(%{"registrada_em" => "2026-11-20T15:00:00Z"}),
      posicao(%{"id" => "nao-e-uuid"}),
      Map.delete(posicao(), "lat"),
      "nem é um mapa"
    ]

    assert {:ok, %{aceitas: 1, rejeitadas: 10}} =
             Localizacao.registrar_lote(@aparelho, lote, @agora)

    assert length(gravadas(@aparelho)) == 1
  end

  test "o ponto geográfico é derivado de lat e lon" do
    {:ok, _} = Localizacao.registrar_lote(@aparelho, [posicao()], @agora)

    assert %{rows: [[-20.25, -30.5]]} =
             Repo.query!("SELECT ST_X(ponto::geometry), ST_Y(ponto::geometry) FROM posicoes")
  end

  test "recusa lote acima do limite" do
    lote = List.duplicate(posicao(), Localizacao.tamanho_maximo_lote() + 1)

    assert {:error, :lote_grande_demais} = Localizacao.registrar_lote(@aparelho, lote, @agora)
  end
end
