defmodule Farol.Repo.Migrations.AdicionaEstadoDesde do
  use Ecto.Migration

  def change do
    alter table(:aparelhos) do
      # Quando o aparelho entrou no estado e no lugar em que está: "em Casa há 2 h".
      add :estado_desde, :utc_datetime_usec
    end
  end
end
