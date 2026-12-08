defmodule Farol.Repo.Migrations.AdicionaAvisosDeLugarEBateria do
  use Ecto.Migration

  def up do
    alter table(:aparelhos) do
      # Lugar em que o grupo foi avisado de que o aparelho chegou e de onde ainda
      # não foi avisado de que saiu.
      add :lugar_avisado_id, references(:lugares, type: :binary_id, on_delete: :nilify_all)
      # O grupo já foi avisado da bateria no fim; volta a falso quando ela carrega.
      add :bateria_baixa_avisada, :boolean, null: false, default: false
    end

    flush()

    # Quem já está em um lugar não "chega" nele na primeira posição depois desta migração.
    execute "UPDATE aparelhos SET lugar_avisado_id = lugar_id"
  end

  def down do
    alter table(:aparelhos) do
      remove :lugar_avisado_id
      remove :bateria_baixa_avisada
    end
  end
end
