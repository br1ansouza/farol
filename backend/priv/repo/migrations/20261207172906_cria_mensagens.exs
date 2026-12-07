defmodule Farol.Repo.Migrations.CriaMensagens do
  use Ecto.Migration

  def change do
    create table(:mensagens, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :grupo_id, references(:grupos, type: :binary_id, on_delete: :delete_all), null: false
      add :de_id, references(:aparelhos, type: :binary_id, on_delete: :delete_all), null: false
      add :para_id, references(:aparelhos, type: :binary_id, on_delete: :delete_all), null: false
      add :texto, :string, null: false
      # Nulo enquanto o aparelho de destino ainda não buscou a mensagem.
      add :entregue_em, :utc_datetime_usec

      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    # A busca do destinatário é sempre "as minhas, ainda não entregues".
    create index(:mensagens, [:para_id], where: "entregue_em IS NULL", name: :mensagens_pendentes)
  end
end
