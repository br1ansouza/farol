defmodule FarolWeb.SaudeController do
  use FarolWeb, :controller

  alias Ecto.Adapters.SQL

  # Responde só "ok" ou "indisponivel": sem versão, ambiente ou detalhe do erro.
  def show(conn, _params) do
    case SQL.query(Farol.Repo, "SELECT 1", []) do
      {:ok, _} ->
        json(conn, %{status: "ok"})

      {:error, _} ->
        conn |> put_status(:service_unavailable) |> json(%{status: "indisponivel"})
    end
  end
end
