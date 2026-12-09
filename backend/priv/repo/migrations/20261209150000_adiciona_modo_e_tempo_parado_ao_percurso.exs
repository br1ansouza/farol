defmodule Farol.Repo.Migrations.AdicionaModoETempoParadoAoPercurso do
  use Ecto.Migration

  def change do
    alter table(:percursos) do
      # "veiculo" ou "a_pe". Os que já existem foram todos de veículo.
      add :modo, :string, null: false, default: "veiculo"
      add :parado_s, :integer, null: false, default: 0
    end
  end
end
