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
    field :visto_em, :utc_datetime_usec
    field :ultima_lat, :float
    field :ultima_lon, :float
    field :ultima_precisao_m, :float
    field :ultima_velocidade_ms, :float
    field :ultimo_estado, :string
    field :ultima_bateria, :integer
    field :estado_desde, :utc_datetime_usec
    field :pausado, :boolean, default: false
    field :lugar_desde, :utc_datetime_usec
    field :permanencia_avisada_dias, :integer, default: 0
    field :bateria_baixa_avisada, :boolean, default: false

    belongs_to :grupo, Farol.Acesso.Grupo
    belongs_to :lugar, Farol.Lugares.Lugar
    belongs_to :lugar_avisado, Farol.Lugares.Lugar

    timestamps()
  end
end
