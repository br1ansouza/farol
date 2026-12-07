defmodule FarolWeb.PerfilControllerTest do
  use FarolWeb.ConnCase, async: false

  import Farol.AcessoFixtures

  alias Farol.Acesso.Limite
  alias Vix.Vips.{Image, Operation}

  setup do
    Limite.zerar()
    {:ok, imagem} = Operation.black(400, 300, bands: 3)
    {:ok, jpeg} = Image.write_to_buffer(imagem, ".jpg")
    %{foto: Base.encode64(jpeg)}
  end

  test "envia a foto e o grupo passa a ver o hash", %{conn: conn, foto: foto} do
    dono = grupo_fixture()

    %{"foto_hash" => hash} =
      conn |> requisitar(dono, :put, "/api/perfil/foto", %{"foto" => foto}) |> json_response(200)

    grupo = build_conn() |> requisitar(dono, :get, "/api/grupo") |> json_response(200)
    assert [%{"foto_hash" => ^hash}] = grupo["aparelhos"]

    resposta =
      requisitar(build_conn(), dono, :get, "/api/aparelhos/#{dono.aparelho.id}/foto/pequena")

    assert response(resposta, 200)
    assert get_resp_header(resposta, "content-type") == ["image/webp"]
    assert get_resp_header(resposta, "x-content-type-options") == ["nosniff"]
  end

  test "outro grupo recebe 404 na foto", %{conn: conn, foto: foto} do
    a = grupo_fixture("A")
    b = grupo_fixture("B")
    conn |> requisitar(b, :put, "/api/perfil/foto", %{"foto" => foto}) |> json_response(200)

    assert build_conn()
           |> requisitar(a, :get, "/api/aparelhos/#{b.aparelho.id}/foto/media")
           |> json_response(404)

    assert build_conn()
           |> requisitar(a, :get, "/api/aparelhos/#{b.aparelho.id}/foto/original")
           |> json_response(404)
  end

  test "pausa e retoma o compartilhamento do próprio aparelho", %{conn: conn} do
    dono = grupo_fixture()

    assert conn
           |> requisitar(dono, :put, "/api/perfil/compartilhamento", %{"ativo" => false})
           |> json_response(200) ==
             %{"pausado" => true}

    grupo = build_conn() |> requisitar(dono, :get, "/api/grupo") |> json_response(200)
    assert [%{"pausado" => true}] = grupo["aparelhos"]

    assert build_conn()
           |> requisitar(dono, :put, "/api/perfil/compartilhamento", %{"ativo" => "sim"})
           |> json_response(422)
  end

  test "recusa foto que não é imagem e nome inválido", %{conn: conn} do
    dono = grupo_fixture()

    assert conn
           |> requisitar(dono, :put, "/api/perfil/foto", %{"foto" => Base.encode64("<html>")})
           |> json_response(422)

    assert build_conn()
           |> requisitar(dono, :put, "/api/perfil/foto", %{"foto" => "não é base64"})
           |> json_response(422)

    assert build_conn()
           |> requisitar(dono, :put, "/api/perfil", %{"nome" => "<script>"})
           |> json_response(200) == %{"nome" => "<script>"}

    assert build_conn()
           |> requisitar(dono, :put, "/api/perfil", %{"nome" => ""})
           |> json_response(422)
  end
end
