defmodule FarolWeb.AcessoControllerTest do
  use FarolWeb.ConnCase, async: false

  import Farol.AcessoFixtures

  alias Farol.Acesso
  alias Farol.Acesso.Limite

  setup do
    Limite.zerar()
    # A cota gasta aqui não pode sobrar para o módulo de teste que roda em seguida.
    on_exit(&Limite.zerar/0)
    :ok
  end

  defp aparelho_novo(nome \\ "Tablet") do
    {privada, publica} = nova_chave_de_aparelho()
    {privada, %{"nome" => nome, "chave_publica" => publica}}
  end

  test "criar grupo, entrar com a chave e ver o grupo", %{conn: conn} do
    {privada, aparelho} = aparelho_novo("Moto")

    criado =
      conn
      |> post(~p"/api/grupos", %{
        "nome" => "Família",
        "aparelho" => aparelho
      })
      |> json_response(201)

    assert %{"aparelho_id" => id, "chave" => chave, "grupo" => %{"nome" => "Família"}} = criado

    {_, visita} = aparelho_novo("Visita")
    conn_entrada = post(build_conn(), ~p"/api/entrar", %{"chave" => chave, "aparelho" => visita})
    entrou = json_response(conn_entrada, 201)
    refute Map.has_key?(entrou, "chave")
    assert get_resp_header(conn_entrada, "cache-control") == ["no-store"]

    grupo =
      build_conn()
      |> requisitar(%{aparelho: %{id: id}, privada: privada}, :get, "/api/grupo")
      |> json_response(200)

    assert [%{"nome" => "Moto", "este" => true}, %{"nome" => "Visita", "este" => false}] =
             grupo["aparelhos"]

    assert grupo["aceita_novos"]
  end

  test "criar grupo além da cota do dia responde 429", %{conn: conn} do
    Application.put_env(:farol, :grupos_por_dia, por_origem: 1, no_servidor: 100)

    on_exit(fn ->
      Application.put_env(:farol, :grupos_por_dia, por_origem: 100_000, no_servidor: 100_000)
    end)

    criar = fn ->
      {_, aparelho} = aparelho_novo()
      post(conn, ~p"/api/grupos", %{"nome" => "X", "aparelho" => aparelho})
    end

    assert json_response(criar.(), 201)
    assert json_response(criar.(), 429)
  end

  test "chave errada e grupo trancado respondem igual", %{conn: conn} do
    dono = grupo_fixture()
    {_, aparelho} = aparelho_novo()

    errada = post(conn, ~p"/api/entrar", %{"chave" => "nao-existe", "aparelho" => aparelho})

    build_conn() |> requisitar(dono, :post, "/api/grupo/trancar") |> json_response(200)

    trancado =
      post(build_conn(), ~p"/api/entrar", %{"chave" => dono.chave, "aparelho" => aparelho})

    assert errada.status == 403
    assert trancado.status == 403
    assert errada.resp_body == trancado.resp_body
  end

  describe "assinatura" do
    setup do
      %{dono: grupo_fixture()}
    end

    test "recusa assinatura de outro aparelho, vencida, repetida e corpo adulterado", %{
      dono: dono
    } do
      outro = grupo_fixture("Outro")

      # Aparelho de B assinando como se fosse A.
      assert build_conn()
             |> requisitar(outro, :get, "/api/grupo", nil, como: dono.aparelho.id)
             |> json_response(401)

      velha = System.os_time(:second) - 600

      # Vencida, mas de um aparelho do grupo: recusada sem dizer "você foi removido".
      assert build_conn()
             |> requisitar(dono, :get, "/api/grupo", nil, quando: velha)
             |> json_response(400)

      # Vencida e de quem não é o aparelho: continua 401.
      assert build_conn()
             |> requisitar(outro, :get, "/api/grupo", nil, como: dono.aparelho.id, quando: velha)
             |> json_response(401)

      assert build_conn()
             |> requisitar(dono, :get, "/api/grupo", nil, assinatura: "nao-e-base64!")
             |> json_response(401)

      primeira = requisitar(build_conn(), dono, :get, "/api/grupo")
      assert json_response(primeira, 200)

      repetida =
        build_conn()
        |> Map.put(:req_headers, primeira.req_headers)
        |> get("/api/grupo")

      assert json_response(repetida, 409)
    end

    test "aparelho removido recebe 401 mesmo com relógio errado ou requisição repetida", %{
      dono: dono
    } do
      visita = entrar_fixture(dono.chave, "Visita")
      primeira = requisitar(build_conn(), visita, :get, "/api/grupo")
      assert json_response(primeira, 200)

      :ok = Acesso.remover_aparelho(dono.aparelho, visita.aparelho.id)

      assert build_conn()
             |> Map.put(:req_headers, primeira.req_headers)
             |> get("/api/grupo")
             |> json_response(401)

      velha = System.os_time(:second) - 600

      assert build_conn()
             |> requisitar(visita, :get, "/api/grupo", nil, quando: velha)
             |> json_response(401)
    end

    test "a forma espelhada da mesma assinatura não passa como requisição nova", %{dono: dono} do
      primeira = requisitar(build_conn(), dono, :post, "/api/grupo/trancar")
      assert json_response(primeira, 200)

      [original] = for {"x-farol-assinatura", valor} <- primeira.req_headers, do: valor

      {:"ECDSA-Sig-Value", r, s} =
        :public_key.der_decode(:"ECDSA-Sig-Value", Base.decode64!(original))

      n = 0xFFFFFFFF00000000FFFFFFFFFFFFFFFFBCE6FAADA7179E84F3B9CAC2FC632551

      espelhada =
        :public_key.der_encode(:"ECDSA-Sig-Value", {:"ECDSA-Sig-Value", r, n - s})
        |> Base.encode64()

      refute espelhada == original

      cabecalhos =
        Enum.map(primeira.req_headers, fn
          {"x-farol-assinatura", _} -> {"x-farol-assinatura", espelhada}
          outro -> outro
        end)

      repetida =
        build_conn() |> Map.put(:req_headers, cabecalhos) |> post("/api/grupo/trancar", "")

      assert json_response(repetida, 409)
    end

    test "assinatura não vale para outro caminho", %{dono: dono} do
      assinada = requisitar(build_conn(), dono, :get, "/api/grupo")

      assert build_conn()
             |> Map.put(:req_headers, assinada.req_headers)
             |> get("/api/eventos")
             |> json_response(401)
    end
  end

  test "aparelho removido perde o acesso na hora", %{conn: conn} do
    dono = grupo_fixture()
    visita = entrar_fixture(dono.chave, "Visita")

    assert conn |> requisitar(visita, :get, "/api/grupo") |> json_response(200)

    assert build_conn()
           |> requisitar(dono, :delete, "/api/aparelhos/#{visita.aparelho.id}")
           |> response(204)

    assert build_conn() |> requisitar(visita, :get, "/api/grupo") |> json_response(401)
  end

  test "um grupo não remove nem enxerga aparelho de outro", %{conn: conn} do
    a = grupo_fixture("A")
    b = grupo_fixture("B")

    assert conn |> requisitar(a, :delete, "/api/aparelhos/#{b.aparelho.id}") |> json_response(404)

    eventos = build_conn() |> requisitar(a, :get, "/api/eventos") |> json_response(200)
    assert Enum.map(eventos["eventos"], & &1["tipo"]) == ["grupo_criado"]
  end

  test "trocar a chave devolve a nova e invalida a antiga", %{conn: conn} do
    dono = grupo_fixture()
    {_, aparelho} = aparelho_novo()

    %{"chave" => nova} = conn |> requisitar(dono, :post, "/api/grupo/chave") |> json_response(200)

    assert build_conn()
           |> post(~p"/api/entrar", %{"chave" => dono.chave, "aparelho" => aparelho})
           |> json_response(403)

    assert build_conn()
           |> post(~p"/api/entrar", %{"chave" => nova, "aparelho" => aparelho})
           |> json_response(201)
  end
end
