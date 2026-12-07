defmodule Farol.Repo.Migrations.CriaLugares do
  use Ecto.Migration

  def up do
    create table(:lugares, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :grupo_id, references(:grupos, type: :binary_id, on_delete: :delete_all), null: false
      add :nome, :string, null: false
      add :lat, :float, null: false
      add :lon, :float, null: false
      add :raio_m, :integer, null: false

      timestamps(type: :utc_datetime_usec)
    end

    execute """
    ALTER TABLE lugares
      ADD COLUMN ponto geography(Point, 4326)
      GENERATED ALWAYS AS (ST_SetSRID(ST_MakePoint(lon, lat), 4326)::geography) STORED
    """

    create index(:lugares, [:grupo_id])

    alter table(:aparelhos) do
      # Em que lugar do grupo o aparelho está, pelo último estado conhecido.
      add :lugar_id, references(:lugares, type: :binary_id, on_delete: :nilify_all)
    end
  end

  def down do
    alter table(:aparelhos) do
      remove :lugar_id
    end

    drop table(:lugares)
  end
end
