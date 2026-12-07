defmodule FarolWeb.EndpointTest do
  use FarolWeb.ConnCase, async: false

  test "respostas da api levam os cabeçalhos de segurança", %{conn: conn} do
    conn = get(conn, ~p"/api/saude")

    assert get_resp_header(conn, "x-content-type-options") == ["nosniff"]
    assert get_resp_header(conn, "x-frame-options") == ["DENY"]
    assert get_resp_header(conn, "referrer-policy") == ["no-referrer"]

    assert get_resp_header(conn, "content-security-policy") == [
             "default-src 'none'; frame-ancestors 'none'"
           ]
  end

  test "x-forwarded-for só vale com proxy confiável configurado", %{conn: conn} do
    com_cabecalho = put_req_header(conn, "x-forwarded-for", "203.0.113.7")

    assert get(com_cabecalho, ~p"/api/saude").remote_ip == {127, 0, 0, 1}

    Application.put_env(:farol, :proxy_confiavel, true)
    on_exit(fn -> Application.delete_env(:farol, :proxy_confiavel) end)

    assert get(com_cabecalho, ~p"/api/saude").remote_ip == {203, 0, 113, 7}

    # O cliente pode inventar o começo da lista; vale o que o proxy acrescentou no fim.
    forjado = put_req_header(conn, "x-forwarded-for", "198.51.100.1, 203.0.113.9")
    assert get(forjado, ~p"/api/saude").remote_ip == {203, 0, 113, 9}

    lixo = put_req_header(conn, "x-forwarded-for", "nao-e-ip")
    assert get(lixo, ~p"/api/saude").remote_ip == {127, 0, 0, 1}
  end

  test "corpo acima do limite é recusado antes de processar", %{conn: conn} do
    grande = Jason.encode!(%{"lixo" => String.duplicate("a", 300_000)})

    assert_raise Plug.Parsers.RequestTooLargeError, fn ->
      conn |> put_req_header("content-type", "application/json") |> post(~p"/api/entrar", grande)
    end
  end
end
