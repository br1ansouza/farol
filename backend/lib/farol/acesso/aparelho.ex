defmodule Farol.Acesso.Aparelho do
  @moduledoc false
  use Ecto.Schema

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  @timestamps_opts [type: :utc_datetime_usec]

  schema "aparelhos" do
    field :nome, :string
    field :chave_publica, :binary
    field :foto_hash, :string

    belongs_to :grupo, Farol.Acesso.Grupo

    timestamps()
  end
end
