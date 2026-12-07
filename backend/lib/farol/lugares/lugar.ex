defmodule Farol.Lugares.Lugar do
  @moduledoc false
  use Ecto.Schema

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  @timestamps_opts [type: :utc_datetime_usec]

  schema "lugares" do
    field :nome, :string
    field :lat, :float
    field :lon, :float
    field :raio_m, :integer

    belongs_to :grupo, Farol.Acesso.Grupo

    timestamps()
  end
end
