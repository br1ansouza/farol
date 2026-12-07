defmodule Farol.Repo.Migrations.CriaGruposEAparelhos do
  use Ecto.Migration

  def up do
    create table(:grupos, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :nome, :string, null: false
      # Só o hash: a chave em si nunca fica no servidor.
      add :chave_hash, :binary, null: false
      add :trancado, :boolean, null: false, default: false
      add :tranca_sozinho_em, :utc_datetime_usec, null: false

      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:grupos, [:chave_hash])

    create table(:aparelhos, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :grupo_id, references(:grupos, type: :binary_id, on_delete: :delete_all), null: false
      add :nome, :string, null: false
      add :chave_publica, :binary, null: false

      timestamps(type: :utc_datetime_usec)
    end

    create index(:aparelhos, [:grupo_id])
    create unique_index(:aparelhos, [:chave_publica])

    create table(:eventos, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :grupo_id, references(:grupos, type: :binary_id, on_delete: :delete_all), null: false
      add :tipo, :string, null: false
      # Cópia do nome: o evento continua legível depois que o aparelho é removido.
      add :nome_do_aparelho, :string
      add :aparelho_id, :binary_id

      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    create index(:eventos, [:grupo_id, :inserted_at])

    # As posições de antes eram de aparelhos sem cadastro, só de desenvolvimento.
    execute "DELETE FROM posicoes"

    alter table(:posicoes) do
      modify :aparelho_id, references(:aparelhos, type: :binary_id, on_delete: :delete_all),
        null: false
    end
  end

  def down do
    execute "ALTER TABLE posicoes DROP CONSTRAINT posicoes_aparelho_id_fkey"
    drop table(:eventos)
    drop table(:aparelhos)
    drop table(:grupos)
  end
end
