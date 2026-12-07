defmodule Farol.Perfil.Foto do
  @moduledoc false
  use Ecto.Schema

  @primary_key {:aparelho_id, :binary_id, autogenerate: false}
  @timestamps_opts [type: :utc_datetime_usec]

  schema "fotos" do
    field :pequena, :binary
    field :media, :binary

    timestamps(inserted_at: false)
  end
end
