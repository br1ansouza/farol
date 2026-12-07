defmodule Farol.Repo.Migrations.CriaFotos do
  use Ecto.Migration

  def change do
    # Tabela à parte: autenticar um aparelho não carrega a imagem junto.
    create table(:fotos, primary_key: false) do
      add :aparelho_id, references(:aparelhos, type: :binary_id, on_delete: :delete_all),
        primary_key: true

      add :pequena, :binary, null: false
      add :media, :binary, null: false

      timestamps(type: :utc_datetime_usec, inserted_at: false)
    end

    alter table(:aparelhos) do
      # Hash do conteúdo: muda quando a foto muda, e o aparelho baixa uma vez só.
      add :foto_hash, :string
    end
  end
end
