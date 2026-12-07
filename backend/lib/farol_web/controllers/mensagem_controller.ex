defmodule FarolWeb.MensagemController do
  use FarolWeb, :controller

  alias Farol.Mensagens

  action_fallback FarolWeb.FallbackController

  def create(conn, %{"para" => para, "texto" => texto}) do
    with {:ok, _mensagem} <- Mensagens.enviar(conn.assigns.aparelho, para, texto) do
      send_resp(conn, :no_content, "")
    end
  end

  def create(_conn, _params), do: {:error, :invalido}

  def pendentes(conn, _params) do
    json(conn, %{mensagens: Mensagens.buscar_pendentes(conn.assigns.aparelho)})
  end
end
