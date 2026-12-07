defmodule FarolWeb.PosicaoController do
  use FarolWeb, :controller

  alias Farol.Localizacao
  alias Plug.Conn.Status

  # Provisório: o aparelho se identifica no corpo. Na etapa de acesso o
  # identificador passa a vir da sessão, nunca do que o cliente manda.
  def create(conn, %{"aparelho_id" => aparelho_id, "posicoes" => posicoes})
      when is_list(posicoes) do
    with {:ok, aparelho_id} <- Ecto.UUID.cast(aparelho_id),
         {:ok, resultado} <- Localizacao.registrar_lote(aparelho_id, posicoes) do
      conn
      |> put_resp_header("cache-control", "no-store")
      |> json(resultado)
    else
      {:error, :lote_grande_demais} -> erro(conn, :request_entity_too_large)
      _ -> erro(conn, :unprocessable_entity)
    end
  end

  def create(conn, _params), do: erro(conn, :unprocessable_entity)

  defp erro(conn, status) do
    conn
    |> put_status(status)
    |> put_view(json: FarolWeb.ErrorJSON)
    |> render(:"#{Status.code(status)}")
  end
end
