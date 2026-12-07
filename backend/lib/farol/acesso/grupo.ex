defmodule Farol.Acesso.Grupo do
  @moduledoc false
  use Ecto.Schema

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  @timestamps_opts [type: :utc_datetime_usec]

  schema "grupos" do
    field :nome, :string
    field :chave_hash, :binary, redact: true
    field :trancado, :boolean, default: false
    field :tranca_sozinho_em, :utc_datetime_usec

    has_many :aparelhos, Farol.Acesso.Aparelho

    timestamps()
  end
end
