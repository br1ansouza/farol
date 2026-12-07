defmodule FarolWeb.ConviteController do
  @moduledoc """
  Página do convite: o endereço que vai na mensagem (`https://servidor/entrar#chave`).

  Com o app instalado e o vínculo verificado pelo Android, o link abre direto no
  app e esta página nem aparece. Sem isso, ela tenta abrir o app e, se ele não
  estiver instalado, leva para o download.

  A chave vai no fragmento do endereço, que o navegador não envia: o servidor
  não a recebe e ela não aparece em log nenhum.
  """
  use FarolWeb, :controller

  @download "https://github.com/br1ansouza/farol/releases/tag/apk-latest"
  @pacote Application.compile_env!(:farol, [:app_android, :pacote])

  @estilo """
  :root { color-scheme: light dark; }
  body {
    margin: 0; min-height: 100vh; display: flex; align-items: center; justify-content: center;
    font: 16px/1.5 system-ui, sans-serif; background: #f4f4f5; color: #18191b;
  }
  main { max-width: 22rem; padding: 2rem 1.5rem; text-align: center; }
  h1 { font-size: 1.75rem; margin: 0 0 .5rem; }
  p { margin: .5rem 0; }
  a { display: block; margin-top: 1rem; color: inherit; }
  a.botao {
    padding: .9rem 1rem; border-radius: .9rem; background: #18191b; color: #f4f4f5;
    font-weight: 600; text-decoration: none;
  }
  .nota { font-size: .875rem; opacity: .7; }
  [hidden] { display: none; }
  @media (prefers-color-scheme: dark) {
    body { background: #18191b; color: #f4f4f5; }
    a.botao { background: #f4f4f5; color: #18191b; }
  }
  """

  # A chave é conferida antes de qualquer uso e só entra em um endereço montado
  # aqui; o texto da página muda por textContent.
  @roteiro """
  (function () {
    var abrir = document.getElementById('abrir');
    var texto = document.getElementById('texto');
    var baixar = document.getElementById('baixar').href;
    var chave = location.hash.slice(1);
    if (!/^[A-Za-z0-9_-]{43}$/.test(chave)) {
      texto.textContent = 'Este convite está incompleto. Peça para mandarem o link de novo.';
      abrir.hidden = true;
      return;
    }
    if (!/Android/i.test(navigator.userAgent)) {
      texto.textContent = 'O Farol é um app para Android. Abra este link no celular.';
      abrir.hidden = true;
      return;
    }
    var destino = 'intent://entrar?c=' + chave + '#Intent;scheme=farol;package=' +
      abrir.dataset.pacote + ';S.browser_fallback_url=' + encodeURIComponent(baixar) + ';end';
    abrir.href = destino;
    location.href = destino;
  })();
  """

  @pagina """
  <!doctype html>
  <html lang="pt-BR">
  <head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <meta name="robots" content="noindex">
  <title>Convite do Farol</title>
  <style>#{@estilo}</style>
  </head>
  <body>
  <main>
  <h1>Farol</h1>
  <p id="texto">Você recebeu um convite para um grupo do Farol.</p>
  <a id="abrir" class="botao" data-pacote="#{@pacote}" href="#">Abrir no Farol</a>
  <a id="baixar" href="#{@download}">Não tem o app? Baixar o Farol</a>
  <p class="nota">Depois de instalar, volte à mensagem e toque no link de novo.</p>
  </main>
  <script>#{@roteiro}</script>
  </body>
  </html>
  """

  # Estilo e roteiro são os desta página e mais nenhum: a política traz o hash dos dois.
  @hash_do_estilo Base.encode64(:crypto.hash(:sha256, @estilo))
  @hash_do_roteiro Base.encode64(:crypto.hash(:sha256, @roteiro))

  def show(conn, _params) do
    conn
    |> put_resp_content_type("text/html")
    |> put_resp_header("content-security-policy", politica())
    |> put_resp_header("x-content-type-options", "nosniff")
    |> put_resp_header("x-frame-options", "DENY")
    |> put_resp_header("referrer-policy", "no-referrer")
    |> put_resp_header("cache-control", "public, max-age=300")
    |> send_resp(200, @pagina)
  end

  @doc """
  Diz ao Android que os links `https://servidor/entrar` pertencem ao app assinado
  com este certificado. É o que permite abrir o convite direto no app.
  """
  def vinculos(conn, _params) do
    app = Application.fetch_env!(:farol, :app_android)

    json(conn, [
      %{
        relation: ["delegate_permission/common.handle_all_urls"],
        target: %{
          namespace: "android_app",
          package_name: app[:pacote],
          sha256_cert_fingerprints: app[:certificados]
        }
      }
    ])
  end

  defp politica do
    Enum.join(
      [
        "default-src 'none'",
        "style-src 'sha256-#{@hash_do_estilo}'",
        "script-src 'sha256-#{@hash_do_roteiro}'",
        "base-uri 'none'",
        "form-action 'none'",
        "frame-ancestors 'none'"
      ],
      "; "
    )
  end
end
