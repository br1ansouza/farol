defmodule FarolWeb.SocketController do
  use FarolWeb, :controller

  alias Farol.Acesso.Limite
  alias FarolWeb.AparelhoSocket

  action_fallback FarolWeb.FallbackController

  # O app pede um token cada vez que abre o socket. Muito acima disto é alguém
  # empilhando conexões no servidor, que é um só para todos os grupos.
  @tokens_por_minuto 20

  def create(conn, _params) do
    aparelho = conn.assigns.aparelho

    if Limite.permitir?({:socket, aparelho.id}, @tokens_por_minuto, 60) do
      json(conn, %{
        token: AparelhoSocket.token_para(aparelho),
        topico: "grupo:#{aparelho.grupo_id}",
        caixa: "caixa:#{aparelho.id}"
      })
    else
      {:error, :muitas_tentativas}
    end
  end
end
