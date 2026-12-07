defmodule FarolWeb.PosicaoControllerTest do
  use FarolWeb.ConnCase, async: true

  import Ecto.Query
  import Farol.AcessoFixtures

  alias Farol.Localizacao.Posicao
  alias Farol.Repo

  defp corpo do
    %{
      "posicoes" => [
        %{
          "id" => Ecto.UUID.generate(),
          "registrada_em" => DateTime.utc_now() |> DateTime.to_iso8601(),
          "lat" => -30.5,
          "lon" => -20.25,
          "precisao_m" => 12.0,
          "estado" => "parado"
        }
      ]
    }
  end

  test "grava as posições no aparelho que assinou", %{conn: conn} do
    dono = grupo_fixture()

    conn = requisitar(conn, dono, :post, "/api/posicoes", corpo())

    assert json_response(conn, 200) == %{"aceitas" => 1, "rejeitadas" => 0}
    assert get_resp_header(conn, "cache-control") == ["no-store"]

    assert Repo.aggregate(from(p in Posicao, where: p.aparelho_id == ^dono.aparelho.id), :count) ==
             1
  end

  test "aparelho_id no corpo é ignorado: ninguém envia posição em nome de outro", %{conn: conn} do
    a = grupo_fixture("Grupo A")
    b = grupo_fixture("Grupo B")

    conn =
      requisitar(conn, a, :post, "/api/posicoes", Map.put(corpo(), "aparelho_id", b.aparelho.id))

    assert json_response(conn, 200)["aceitas"] == 1
    assert Repo.aggregate(from(p in Posicao, where: p.aparelho_id == ^b.aparelho.id), :count) == 0
    assert Repo.aggregate(from(p in Posicao, where: p.aparelho_id == ^a.aparelho.id), :count) == 1
  end

  test "recusa sem assinatura", %{conn: conn} do
    assert conn |> post(~p"/api/posicoes", corpo()) |> json_response(401)
  end

  test "responde 422 para corpo fora do formato", %{conn: conn} do
    dono = grupo_fixture()

    assert conn
           |> requisitar(dono, :post, "/api/posicoes", %{"posicoes" => "x"})
           |> json_response(422)
  end
end
