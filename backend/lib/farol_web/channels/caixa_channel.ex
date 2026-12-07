defmodule FarolWeb.CaixaChannel do
  @moduledoc """
  Aviso de recado novo para um aparelho. Cada aparelho só entra na própria caixa.
  """
  use FarolWeb, :channel

  @impl true
  def join("caixa:" <> aparelho_id, _params, socket) do
    if aparelho_id == socket.assigns.aparelho_id, do: {:ok, socket}, else: {:error, %{}}
  end

  @impl true
  def handle_in(_evento, _dados, socket), do: {:stop, :normal, socket}
end
