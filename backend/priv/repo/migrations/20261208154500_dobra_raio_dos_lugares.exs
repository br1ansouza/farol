defmodule Farol.Repo.Migrations.DobraRaioDosLugares do
  use Ecto.Migration

  # Os raios de 10, 15 e 20 m ficaram curtos: quem estava em casa aparecia fora.
  # As opções passam a 20, 30 e 40 m, e os lugares que já existem acompanham.
  def up do
    execute "UPDATE lugares SET raio_m = raio_m * 2 WHERE raio_m <= 20"
  end

  def down do
    execute "UPDATE lugares SET raio_m = raio_m / 2 WHERE raio_m > 20"
  end
end
