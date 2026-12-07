defmodule FarolWeb.ConviteControllerTest do
  use FarolWeb.ConnCase, async: true

  test "a página do convite abre sem credencial e só roda o próprio roteiro", %{conn: conn} do
    conn = get(conn, "/entrar")
    pagina = html_response(conn, 200)

    assert pagina =~ "intent://entrar?c="
    assert pagina =~ "https://github.com/br1ansouza/farol/releases/tag/apk-latest"

    [politica] = get_resp_header(conn, "content-security-policy")
    assert politica =~ "default-src 'none'"
    refute politica =~ "unsafe"

    # O hash da política é o do roteiro que está na página, byte a byte.
    [_, roteiro] = Regex.run(~r{<script>(.*)</script>}s, pagina)
    hash = Base.encode64(:crypto.hash(:sha256, roteiro))
    assert politica =~ "script-src 'sha256-#{hash}'"

    assert get_resp_header(conn, "referrer-policy") == ["no-referrer"]
    assert get_resp_header(conn, "x-frame-options") == ["DENY"]
  end

  test "o vínculo com o app traz o pacote e o certificado de release", %{conn: conn} do
    assert [%{"relation" => [relacao], "target" => alvo}] =
             conn |> get("/.well-known/assetlinks.json") |> json_response(200)

    assert relacao == "delegate_permission/common.handle_all_urls"
    assert alvo["package_name"] == "dev.br1ansouza.farol"
    assert [impressao] = alvo["sha256_cert_fingerprints"]
    assert impressao =~ ~r/\A([0-9A-F]{2}:){31}[0-9A-F]{2}\z/
  end
end
