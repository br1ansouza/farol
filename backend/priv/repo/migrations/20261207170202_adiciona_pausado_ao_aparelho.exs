defmodule Farol.Repo.Migrations.AdicionaPausadoAoAparelho do
  use Ecto.Migration

  def change do
    alter table(:aparelhos) do
      # Quem pausou o compartilhamento aparece assim para o grupo, em vez de
      # parecer parado no último lugar.
      add :pausado, :boolean, null: false, default: false
    end
  end
end
