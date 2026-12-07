defmodule FarolWeb.Plugs.TokenDeDesenvolvimento do
  @moduledoc """
  Proteção provisória da rota de ingestão, até existir a sessão por aparelho.

  Sem `:token_ingestao_dev` configurado (produção), a rota responde 404 como se
  não existisse. Com ele, exige `authorization: Bearer <token>`.
  """
  import Plug.Conn

  alias Plug.Conn.Status

  def init(opts), do: opts

  def call(conn, _opts) do
    case Application.get_env(:farol, :token_ingestao_dev) do
      token when is_binary(token) and byte_size(token) >= 32 -> exigir(conn, token)
      _ -> recusar(conn, :not_found)
    end
  end

  defp exigir(conn, esperado) do
    with ["Bearer " <> recebido] <- get_req_header(conn, "authorization"),
         true <- Plug.Crypto.secure_compare(recebido, esperado) do
      conn
    else
      _ -> recusar(conn, :unauthorized)
    end
  end

  defp recusar(conn, status) do
    conn
    |> put_status(status)
    |> Phoenix.Controller.put_view(json: FarolWeb.ErrorJSON)
    |> Phoenix.Controller.render(:"#{Status.code(status)}")
    |> halt()
  end
end
