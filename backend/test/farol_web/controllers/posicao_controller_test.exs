defmodule FarolWeb.PosicaoControllerTest do
  use FarolWeb.ConnCase, async: false

  @token "token-de-teste-com-pelo-menos-32-caracteres"
  @aparelho "0b8f6c1e-3a55-4f0e-9d0a-5d2f6f1f7a10"

  defp corpo do
    %{
      "aparelho_id" => @aparelho,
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

  defp autenticado(conn, token \\ @token),
    do: put_req_header(conn, "authorization", "Bearer " <> token)

  test "aceita o lote com o token", %{conn: conn} do
    conn = conn |> autenticado() |> post(~p"/api/posicoes", corpo())

    assert json_response(conn, 200) == %{"aceitas" => 1, "rejeitadas" => 0}
    assert get_resp_header(conn, "cache-control") == ["no-store"]
  end

  test "recusa sem token e com token errado", %{conn: conn} do
    assert conn |> post(~p"/api/posicoes", corpo()) |> json_response(401)

    assert conn
           |> autenticado("token-errado-com-pelo-menos-32-caracteres!")
           |> post(~p"/api/posicoes", corpo())
           |> json_response(401)
  end

  test "responde 422 para corpo fora do formato", %{conn: conn} do
    assert conn
           |> autenticado()
           |> post(~p"/api/posicoes", %{"posicoes" => "x"})
           |> json_response(422)

    assert conn
           |> autenticado()
           |> post(~p"/api/posicoes", %{corpo() | "aparelho_id" => "nao-e-uuid"})
           |> json_response(422)
  end

  test "sem token configurado a rota some", %{conn: conn} do
    Application.delete_env(:farol, :token_ingestao_dev)
    on_exit(fn -> Application.put_env(:farol, :token_ingestao_dev, @token) end)

    assert conn |> autenticado() |> post(~p"/api/posicoes", corpo()) |> json_response(404)
  end
end
