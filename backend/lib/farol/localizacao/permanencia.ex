defmodule Farol.Localizacao.Permanencia do
  @moduledoc """
  Avisa o grupo quando um aparelho completa 7, 14 e 30 dias sem sair de um
  lugar: "não sai de Casa há 7 dias". Depois dos 30 dias, não avisa mais.

  A conferência roda quando chega posição do próprio aparelho. Parado, ele
  ainda manda um batimento de tempos em tempos, então não depende de tarefa
  agendada (o servidor gratuito dorme e perderia a hora).
  """

  import Ecto.Query

  alias Farol.Acesso.Aparelho
  alias Farol.Lugares.Lugar
  alias Farol.Mensagens.Mensagem
  alias Farol.Repo

  @marcos_em_dias [7, 14, 30]

  def conferir(%Aparelho{lugar_desde: nil}, _lugar, _agora), do: :ok
  def conferir(_aparelho, nil, _agora), do: :ok

  def conferir(%Aparelho{} = aparelho, %Lugar{} = lugar, agora) do
    dias = DateTime.diff(agora, aparelho.lugar_desde, :day)
    marco = @marcos_em_dias |> Enum.filter(&(&1 <= dias)) |> List.last()

    if marco && marco > aparelho.permanencia_avisada_dias && marcar(aparelho.id, marco) do
      avisar(aparelho, "não sai de #{lugar.nome} há #{marco} dias")
    end

    :ok
  end

  # Duas posições no mesmo instante não geram dois avisos: só quem muda a linha avisa.
  defp marcar(aparelho_id, marco) do
    {quantos, _} =
      Repo.update_all(
        from(a in Aparelho, where: a.id == ^aparelho_id and a.permanencia_avisada_dias < ^marco),
        set: [permanencia_avisada_dias: marco]
      )

    quantos == 1
  end

  # Vai para todos do grupo, inclusive o próprio aparelho, pelo caminho dos recados.
  defp avisar(aparelho, texto) do
    destinos = Repo.all(from a in Aparelho, where: a.grupo_id == ^aparelho.grupo_id, select: a.id)
    agora = DateTime.utc_now()

    Repo.insert_all(
      Mensagem,
      Enum.map(destinos, fn para_id ->
        %{
          id: Ecto.UUID.generate(),
          grupo_id: aparelho.grupo_id,
          de_id: aparelho.id,
          para_id: para_id,
          texto: texto,
          automatica: true,
          inserted_at: agora
        }
      end)
    )

    Enum.each(destinos, &FarolWeb.Endpoint.broadcast("caixa:#{&1}", "mensagem", %{}))
  end
end
