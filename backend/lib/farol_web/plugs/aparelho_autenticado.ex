defmodule FarolWeb.Plugs.AparelhoAutenticado do
  @moduledoc """
  Identifica o aparelho pela assinatura da requisição e o deixa em
  `conn.assigns.aparelho`. Tudo que vem depois parte dele, nunca de um
  identificador mandado pelo cliente.
  """
  import Plug.Conn

  alias Farol.Acesso
  alias FarolWeb.CorpoBruto

  def init(opcoes), do: opcoes

  def call(conn, _opcoes) do
    with [aparelho_id] <- get_req_header(conn, "x-farol-aparelho"),
         [quando] <- get_req_header(conn, "x-farol-quando"),
         [assinatura] <- get_req_header(conn, "x-farol-assinatura"),
         {:ok, aparelho} <-
           Acesso.autenticar(
             aparelho_id,
             quando,
             assinatura,
             conn.method,
             caminho(conn),
             CorpoBruto.de(conn)
           ) do
      conn
      |> assign(:aparelho, aparelho)
      |> put_resp_header("cache-control", "no-store")
    else
      _ ->
        conn
        |> put_status(:unauthorized)
        |> Phoenix.Controller.put_view(json: FarolWeb.ErrorJSON)
        |> Phoenix.Controller.render(:"401")
        |> halt()
    end
  end

  defp caminho(%{query_string: ""} = conn), do: conn.request_path
  defp caminho(conn), do: conn.request_path <> "?" <> conn.query_string
end
