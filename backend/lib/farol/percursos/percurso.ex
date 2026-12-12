defmodule Farol.Percursos.Percurso do
  @moduledoc false
  use Ecto.Schema

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  @timestamps_opts [type: :utc_datetime_usec]

  schema "percursos" do
    # Quando o aparelho chegou à parada de onde este percurso saiu. Refazer a
    # partir das posições desse instante em diante dá de novo este percurso.
    field :origem_em, :utc_datetime_usec
    field :inicio_em, :utc_datetime_usec
    field :fim_em, :utc_datetime_usec
    field :ultima_posicao_em, :utc_datetime_usec
    field :origem, :string
    field :destino, :string
    field :distancia_m, :float
    field :duracao_s, :integer
    field :velocidade_media_ms, :float
    field :velocidade_maxima_ms, :float
    field :modo, :string, default: "veiculo"
    field :parado_s, :integer, default: 0

    belongs_to :aparelho, Farol.Acesso.Aparelho
    belongs_to :grupo, Farol.Acesso.Grupo

    timestamps()
  end
end
