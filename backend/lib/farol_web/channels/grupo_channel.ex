defmodule FarolWeb.GrupoChannel do
  @moduledoc """
  Tempo real do grupo. Só entrega; o aparelho não envia nada por aqui.
  """
  use FarolWeb, :channel

  alias Farol.Acesso.Aparelho
  alias Farol.Repo

  @impl true
  def join("grupo:" <> grupo_id, _params, socket) do
    # Confere no banco, agora, se o aparelho é deste grupo: o nome do tópico não prova nada.
    case Repo.get(Aparelho, socket.assigns.aparelho_id) do
      %Aparelho{grupo_id: ^grupo_id} -> {:ok, socket}
      _ -> {:error, %{}}
    end
  end

  @impl true
  def handle_in(_evento, _dados, socket), do: {:stop, :normal, socket}
end
