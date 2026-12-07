defmodule Farol.Acesso.Evento do
  @moduledoc """
  O que aconteceu no grupo e todos precisam ver: ninguém entra em silêncio.
  """
  use Ecto.Schema

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  @timestamps_opts [type: :utc_datetime_usec]

  schema "eventos" do
    field :tipo, :string
    field :nome_do_aparelho, :string
    field :aparelho_id, :binary_id

    belongs_to :grupo, Farol.Acesso.Grupo

    timestamps(updated_at: false)
  end
end
