defmodule Farol.Repo.Migrations.PercursoGuardaAParadaDeOrigem do
  use Ecto.Migration

  def up do
    # Os percursos gravados até aqui saíram cortados: a comparação de horário
    # descartava posições como se fossem antigas. Eles são refeitos a partir das
    # posições na migração seguinte, e por isso a coluna nova nasce sem nulos.
    execute "DELETE FROM percursos"

    alter table(:percursos) do
      # Quando o aparelho chegou à parada de onde o percurso saiu.
      add :origem_em, :utc_datetime_usec, null: false
    end
  end

  def down do
    alter table(:percursos) do
      remove :origem_em
    end
  end
end
