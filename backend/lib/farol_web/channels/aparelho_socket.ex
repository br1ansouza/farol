defmodule FarolWeb.AparelhoSocket do
  @moduledoc """
  Socket de um aparelho. Entra com um token de vida curta, tirado de uma
  requisição assinada; a credencial do aparelho nunca passa pela WebView.
  """
  use Phoenix.Socket

  alias Farol.Acesso.{Aparelho, Limite}
  alias Farol.Repo

  @validade_do_token_s 60

  channel "grupo:*", FarolWeb.GrupoChannel
  channel "caixa:*", FarolWeb.CaixaChannel

  def token_para(%Aparelho{id: id}),
    do: Phoenix.Token.sign(FarolWeb.Endpoint, "socket do aparelho", id)

  @impl true
  def connect(%{"token" => token}, socket, _info) do
    with {:ok, id} <-
           Phoenix.Token.verify(FarolWeb.Endpoint, "socket do aparelho", token,
             max_age: @validade_do_token_s
           ),
         %Aparelho{} <- Repo.get(Aparelho, id),
         # Uma conexão por token: quem copiar o token de um log não abre outra.
         true <- Limite.primeira_vez?({:token_do_socket, token}, @validade_do_token_s) do
      {:ok, assign(socket, :aparelho_id, id)}
    else
      _ -> :error
    end
  end

  def connect(_params, _socket, _info), do: :error

  # Um tópico por aparelho, para derrubar o socket na hora em que ele é removido.
  @impl true
  def id(socket), do: "aparelho:#{socket.assigns.aparelho_id}"
end
