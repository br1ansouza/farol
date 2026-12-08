defmodule FarolWeb.Plugs.AparelhoAutenticado do
  @moduledoc """
  Identifica o aparelho pela assinatura da requisição e o deixa em
  `conn.assigns.aparelho`. Tudo que vem depois parte dele, nunca de um
  identificador mandado pelo cliente.

  Com `memoria: true`, o aparelho já identificado antes não é lido do banco de
  novo, e o que fica em `conn.assigns.aparelho` traz só id, grupo e chave
  pública.
  """
  import Plug.Conn

  alias Farol.Acesso
  alias FarolWeb.CorpoBruto
  alias FarolWeb.ErrorJSON
  alias Plug.Conn.Status

  def init(opcoes), do: opcoes

  def call(conn, opcoes) do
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
             CorpoBruto.de(conn),
             opcoes
           ) do
      conn
      |> assign(:aparelho, aparelho)
      |> put_resp_header("cache-control", "no-store")
    else
      # A assinatura confere, mas chegou fora do prazo ou repetida: o aparelho
      # continua no grupo. O app trata 401 como "fui removido" e apaga a própria
      # credencial; relógio atrasado ou requisição repetida pela rede não é isso.
      {:error, :fora_do_prazo} -> recusar(conn, :bad_request)
      {:error, :repetida} -> recusar(conn, :conflict)
      _ -> recusar(conn, :unauthorized)
    end
  end

  defp recusar(conn, status) do
    conn
    |> put_status(status)
    |> put_resp_header("cache-control", "no-store")
    |> Phoenix.Controller.json(ErrorJSON.render("#{Status.code(status)}.json", %{}))
    |> halt()
  end

  defp caminho(%{query_string: ""} = conn), do: conn.request_path
  defp caminho(conn), do: conn.request_path <> "?" <> conn.query_string
end
