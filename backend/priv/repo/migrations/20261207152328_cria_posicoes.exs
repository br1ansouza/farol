defmodule Farol.Repo.Migrations.CriaPosicoes do
  use Ecto.Migration

  def up do
    create table(:posicoes, primary_key: false) do
      # Gerado no aparelho: reenviar o mesmo lote não duplica a posição.
      add :id, :binary_id, primary_key: true
      add :aparelho_id, :binary_id, null: false
      add :registrada_em, :utc_datetime_usec, null: false
      add :lat, :float, null: false
      add :lon, :float, null: false
      add :precisao_m, :float, null: false
      add :velocidade_ms, :float
      add :rumo_graus, :float
      add :estado, :string, null: false
      add :bateria, :integer

      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    # Coluna derivada: as consultas espaciais usam o ponto, o Ecto só lê lat e lon.
    execute """
    ALTER TABLE posicoes
      ADD COLUMN ponto geography(Point, 4326)
      GENERATED ALWAYS AS (ST_SetSRID(ST_MakePoint(lon, lat), 4326)::geography) STORED
    """

    create index(:posicoes, [:aparelho_id, :registrada_em])
    # A limpeza diária apaga por data.
    create index(:posicoes, [:registrada_em])
  end

  def down do
    drop table(:posicoes)
  end
end
