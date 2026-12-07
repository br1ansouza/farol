defmodule FarolWeb.EventoController do
  use FarolWeb, :controller

  alias Farol.Acesso

  def index(conn, _params) do
    eventos =
      for evento <- Acesso.eventos(conn.assigns.aparelho) do
        %{
          id: evento.id,
          tipo: evento.tipo,
          aparelho: evento.nome_do_aparelho,
          em: evento.inserted_at
        }
      end

    json(conn, %{eventos: eventos})
  end
end
