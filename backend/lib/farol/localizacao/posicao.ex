defmodule Farol.Localizacao.Posicao do
  @moduledoc """
  Uma posição enviada por um aparelho. O `id` é gerado no aparelho para que o
  reenvio de um lote não duplique nada.
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias Farol.Localizacao.Limpeza

  @estados ~w(parado andando em_veiculo)
  # Leitura pior que isso não serve nem para dizer em que bairro o aparelho está.
  @precisao_maxima_m 2_000
  # 150 m/s: acima de qualquer veículo terrestre, abaixo de erro grosseiro de GPS.
  @velocidade_maxima_ms 150
  @tolerancia_futuro_s 120

  @primary_key {:id, Ecto.UUID, autogenerate: false}
  @foreign_key_type :binary_id
  @timestamps_opts [type: :utc_datetime_usec]

  schema "posicoes" do
    field :aparelho_id, Ecto.UUID
    field :registrada_em, :utc_datetime_usec
    field :lat, :float
    field :lon, :float
    field :precisao_m, :float
    field :velocidade_ms, :float
    field :rumo_graus, :float
    field :estado, :string
    field :bateria, :integer

    timestamps(updated_at: false)
  end

  @obrigatorios ~w(id registrada_em lat lon precisao_m estado)a
  @opcionais ~w(velocidade_ms rumo_graus bateria)a

  def estados, do: @estados

  @doc """
  Valida o que veio do aparelho. `agora` entra por parâmetro para o teste
  controlar o relógio.
  """
  def changeset(aparelho_id, atributos, agora \\ DateTime.utc_now()) do
    %__MODULE__{aparelho_id: aparelho_id}
    |> cast(atributos, @obrigatorios ++ @opcionais)
    |> validate_required(@obrigatorios)
    |> validate_number(:lat, greater_than_or_equal_to: -90, less_than_or_equal_to: 90)
    |> validate_number(:lon, greater_than_or_equal_to: -180, less_than_or_equal_to: 180)
    |> validate_number(:precisao_m, greater_than: 0, less_than_or_equal_to: @precisao_maxima_m)
    |> validate_number(:velocidade_ms,
      greater_than_or_equal_to: 0,
      less_than_or_equal_to: @velocidade_maxima_ms
    )
    |> validate_number(:rumo_graus, greater_than_or_equal_to: 0, less_than: 360)
    |> validate_number(:bateria, greater_than_or_equal_to: 0, less_than_or_equal_to: 100)
    |> validate_inclusion(:estado, @estados)
    |> validate_horario(agora)
  end

  defp validate_horario(changeset, agora) do
    validate_change(changeset, :registrada_em, fn :registrada_em, registrada_em ->
      cond do
        DateTime.diff(registrada_em, agora) > @tolerancia_futuro_s ->
          [registrada_em: "no futuro"]

        # Mais velha que o histórico guardado: seria apagada na próxima limpeza.
        DateTime.diff(agora, registrada_em, :day) >= Limpeza.dias() ->
          [registrada_em: "antiga demais"]

        true ->
          []
      end
    end)
  end
end
