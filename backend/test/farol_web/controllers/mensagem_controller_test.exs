defmodule FarolWeb.MensagemControllerTest do
  use FarolWeb.ConnCase, async: false

  import Farol.AcessoFixtures

  alias Farol.Acesso.Limite

  setup do
    Limite.zerar()
    dono = grupo_fixture()
    %{dono: dono, visita: entrar_fixture(dono.chave, "Visita")}
  end

  test "envia e o destinatário busca uma vez", %{conn: conn, dono: dono, visita: visita} do
    corpo = %{"para" => visita.aparelho.id, "texto" => "Te amo ❤️"}
    assert conn |> requisitar(dono, :post, "/api/mensagens", corpo) |> response(204)

    recebidas =
      build_conn() |> requisitar(visita, :get, "/api/mensagens/pendentes") |> json_response(200)

    assert [%{"texto" => "Te amo ❤️", "de" => "Primeiro"}] = recebidas["mensagens"]

    de_novo =
      build_conn() |> requisitar(visita, :get, "/api/mensagens/pendentes") |> json_response(200)

    assert de_novo["mensagens"] == []
  end

  test "destino de outro grupo responde 404 e corpo inválido 422", %{conn: conn, dono: dono} do
    outro = grupo_fixture("Outro")

    assert conn
           |> requisitar(dono, :post, "/api/mensagens", %{
             "para" => outro.aparelho.id,
             "texto" => "oi"
           })
           |> json_response(404)

    assert build_conn()
           |> requisitar(dono, :post, "/api/mensagens", %{"texto" => "oi"})
           |> json_response(422)
  end
end
