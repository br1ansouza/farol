defmodule Farol.Repo.Migrations.AdicionaPermanenciaNoLugar do
  use Ecto.Migration

  def change do
    alter table(:aparelhos) do
      # Desde quando o aparelho está no lugar atual, sem contar mudança de parado para andando.
      add :lugar_desde, :utc_datetime_usec
      # Último marco de permanência já avisado ao grupo (0, 7, 14 ou 30 dias).
      add :permanencia_avisada_dias, :integer, null: false, default: 0
    end

    alter table(:mensagens) do
      # Aviso gerado pelo servidor, não um recado escrito por alguém: não tem resposta.
      add :automatica, :boolean, null: false, default: false
    end
  end
end
