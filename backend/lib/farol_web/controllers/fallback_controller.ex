defmodule FarolWeb.FallbackController do
  use FarolWeb, :controller

  alias Plug.Conn.Status

  # Erro genérico para fora: o motivo exato fica com o servidor.
  def call(conn, {:error, :muitas_tentativas}), do: erro(conn, :too_many_requests)
  def call(conn, {:error, :recusado}), do: erro(conn, :forbidden)
  def call(conn, {:error, :nao_encontrado}), do: erro(conn, :not_found)
  def call(conn, {:error, :lote_grande_demais}), do: erro(conn, :request_entity_too_large)
  def call(conn, _), do: erro(conn, :unprocessable_entity)

  defp erro(conn, status) do
    conn
    |> put_status(status)
    |> put_resp_header("cache-control", "no-store")
    |> put_view(json: FarolWeb.ErrorJSON)
    |> render(:"#{Status.code(status)}")
  end
end
