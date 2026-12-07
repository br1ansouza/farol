defmodule Farol.Repo.Migrations.AdicionaUltimoEstadoDoAparelho do
  use Ecto.Migration

  def change do
    # Último estado conhecido de cada aparelho: é o que o app mostra ao abrir,
    # sem consultar o histórico de posições.
    alter table(:aparelhos) do
      add :visto_em, :utc_datetime_usec
      add :ultima_lat, :float
      add :ultima_lon, :float
      add :ultima_precisao_m, :float
      add :ultima_velocidade_ms, :float
      add :ultimo_estado, :string
      add :ultima_bateria, :integer
    end
  end
end
