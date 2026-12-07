defmodule FarolWeb.AparelhoController do
  use FarolWeb, :controller

  alias Farol.Acesso

  action_fallback FarolWeb.FallbackController

  def delete(conn, %{"id" => id}) do
    with :ok <- Acesso.remover_aparelho(conn.assigns.aparelho, id) do
      send_resp(conn, :no_content, "")
    end
  end
end
