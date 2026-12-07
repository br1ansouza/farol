defmodule FarolWeb.PosicaoController do
  use FarolWeb, :controller

  alias Farol.Localizacao

  action_fallback FarolWeb.FallbackController

  # De quem é a posição vem da assinatura, nunca do corpo.
  def create(conn, %{"posicoes" => posicoes}) when is_list(posicoes) do
    with {:ok, resultado} <- Localizacao.registrar_lote(conn.assigns.aparelho.id, posicoes) do
      json(conn, resultado)
    end
  end

  def create(_conn, _params), do: {:error, :invalido}
end
