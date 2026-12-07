defmodule Farol.Mensagens.Mensagem do
  @moduledoc false
  use Ecto.Schema

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  @timestamps_opts [type: :utc_datetime_usec]

  schema "mensagens" do
    field :texto, :string
    field :entregue_em, :utc_datetime_usec
    field :automatica, :boolean, default: false

    belongs_to :grupo, Farol.Acesso.Grupo
    belongs_to :de, Farol.Acesso.Aparelho
    belongs_to :para, Farol.Acesso.Aparelho

    timestamps(updated_at: false)
  end
end
