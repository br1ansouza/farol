defmodule FarolWeb.SocketController do
  use FarolWeb, :controller

  alias FarolWeb.AparelhoSocket

  def create(conn, _params) do
    aparelho = conn.assigns.aparelho

    json(conn, %{
      token: AparelhoSocket.token_para(aparelho),
      topico: "grupo:#{aparelho.grupo_id}",
      caixa: "caixa:#{aparelho.id}"
    })
  end
end
