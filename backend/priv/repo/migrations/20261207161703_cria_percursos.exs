defmodule Farol.Repo.Migrations.CriaPercursos do
  use Ecto.Migration

  def up do
    create table(:percursos, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :aparelho_id, references(:aparelhos, type: :binary_id, on_delete: :delete_all),
        null: false

      add :grupo_id, references(:grupos, type: :binary_id, on_delete: :delete_all), null: false
      add :inicio_em, :utc_datetime_usec, null: false
      # Nulo enquanto o percurso está em andamento.
      add :fim_em, :utc_datetime_usec
      add :ultima_posicao_em, :utc_datetime_usec, null: false
      add :origem, :string
      add :destino, :string
      add :distancia_m, :float
      add :duracao_s, :integer
      add :velocidade_media_ms, :float
      add :velocidade_maxima_ms, :float

      timestamps(type: :utc_datetime_usec)
    end

    # Traçado simplificado: sobrevive à limpeza das posições brutas.
    execute "ALTER TABLE percursos ADD COLUMN tracado geometry(LineString, 4326)"

    create index(:percursos, [:grupo_id, :inicio_em])
    # No máximo um percurso em andamento por aparelho.
    create unique_index(:percursos, [:aparelho_id],
             where: "fim_em IS NULL",
             name: :percursos_em_andamento
           )
  end

  def down do
    drop table(:percursos)
  end
end
