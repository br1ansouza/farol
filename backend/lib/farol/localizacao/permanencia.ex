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
  alias Farol.Mensagens
  alias Farol.Repo

  @marcos_em_dias [7, 14, 30]

  def conferir(%Aparelho{lugar_desde: nil}, _lugar, _agora), do: :ok
  def conferir(_aparelho, nil, _agora), do: :ok

  def conferir(%Aparelho{} = aparelho, %Lugar{} = lugar, agora) do
    dias = DateTime.diff(agora, aparelho.lugar_desde, :day)
    marco = @marcos_em_dias |> Enum.filter(&(&1 <= dias)) |> List.last()

    if marco && marco > aparelho.permanencia_avisada_dias && marcar(aparelho.id, marco) do
      texto = "não sai de #{lugar.nome} há #{marco} dias"
      # Vai para todos do grupo, inclusive o próprio aparelho.
      Mensagens.avisar_grupo(aparelho, texto, incluir_o_proprio: true)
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
end
