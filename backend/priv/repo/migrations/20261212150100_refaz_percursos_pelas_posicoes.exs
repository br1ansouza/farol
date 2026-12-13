defmodule Farol.Repo.Migrations.RefazPercursosPelasPosicoes do
  use Ecto.Migration

  # Percurso é dado derivado: tudo que foi apagado na migração anterior sai de
  # novo das posições que o servidor ainda guarda, agora separado por parada.
  def up do
    flush()

    # A função pode mudar de lugar um dia. Banco montado do zero não tem posição
    # a refazer, e esta migração não pode quebrar por isso.
    if Code.ensure_loaded?(Farol.Percursos) and
         function_exported?(Farol.Percursos, :refazer_todos, 0) do
      Farol.Percursos.refazer_todos()
    end
  end

  def down, do: :ok
end
