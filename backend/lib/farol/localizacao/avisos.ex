defmodule Farol.Localizacao.Avisos do
  @moduledoc """
  Avisa o grupo do que acontece com um aparelho sem ninguém estar olhando o
  mapa: chegou a um lugar, saiu dele, ficou com a bateria no fim.

  A conferência roda quando chega posição do próprio aparelho, como a da
  permanência, e o aviso segue pelo caminho dos recados. O próprio aparelho não
  recebe: ele sabe onde está.
  """

  import Ecto.Query

  alias Farol.Acesso.Aparelho
  alias Farol.Acesso.Limite
  alias Farol.Lugares.Lugar
  alias Farol.Mensagens
  alias Farol.Repo

  # Posição que ficou na fila do aparelho e subiu tarde não vira notícia.
  @recente_s 15 * 60
  # Passar de carro em frente a um lugar não é chegar (~11 km/h).
  @velocidade_de_chegada_ms 3.0
  @bateria_baixa 10
  # Só volta a avisar depois de a bateria subir com folga.
  @bateria_recuperada 20
  @avisos_por_janela 6
  @janela_de_avisos_s 10 * 60

  @doc """
  Confere a posição nova contra o que o grupo já foi avisado. `anterior` é o
  aparelho como estava antes desta posição; `lugar`, o lugar em que ela cai,
  se cair em algum.
  """
  def conferir(%Aparelho{} = anterior, posicao, lugar, agora) do
    recente = DateTime.diff(agora, posicao.registrada_em, :second) <= @recente_s
    # Na primeira posição o aparelho não chegou a lugar nenhum: já estava lá.
    primeira = is_nil(anterior.visto_em)

    chegada_ou_saida(anterior, posicao, lugar, recente and not primeira)
    bateria(anterior, posicao.bateria, recente)
    :ok
  end

  # Chegou: está em um lugar que não é o último avisado, parado ou devagar.
  defp chegada_ou_saida(
         %Aparelho{lugar_avisado_id: avisado} = anterior,
         posicao,
         %Lugar{id: id, nome: nome},
         avisa
       )
       when id != avisado do
    if devagar?(posicao) and trocar_lugar_avisado(anterior.id, avisado, id) and avisa do
      avisar(anterior, "chegou em #{nome}")
    end
  end

  # Saiu: fora de qualquer lugar e em movimento. Fora e parado é leitura ruim de
  # quem continua onde estava: ninguém é avisado e nada muda.
  defp chegada_ou_saida(
         %Aparelho{lugar_avisado_id: avisado} = anterior,
         %{estado: estado},
         nil,
         avisa
       )
       when not is_nil(avisado) and estado != "parado" do
    nome = Repo.one(from l in Lugar, where: l.id == ^avisado, select: l.nome)

    if trocar_lugar_avisado(anterior.id, avisado, nil) and avisa and is_binary(nome) do
      avisar(anterior, "saiu de #{nome}")
    end
  end

  defp chegada_ou_saida(_anterior, _posicao, _lugar, _avisa), do: :ok

  defp devagar?(%{velocidade_ms: velocidade}) when is_number(velocidade),
    do: velocidade <= @velocidade_de_chegada_ms

  defp devagar?(_posicao), do: true

  # Só quem muda a linha avisa: duas posições ao mesmo tempo não geram dois avisos.
  defp trocar_lugar_avisado(aparelho_id, nil, para) do
    sem_aviso = from a in Aparelho, where: a.id == ^aparelho_id and is_nil(a.lugar_avisado_id)
    mudou?(sem_aviso, lugar_avisado_id: para)
  end

  defp trocar_lugar_avisado(aparelho_id, de, para) do
    com_aviso = from a in Aparelho, where: a.id == ^aparelho_id and a.lugar_avisado_id == ^de
    mudou?(com_aviso, lugar_avisado_id: para)
  end

  # Posição antiga não marca nada: o aviso sai na próxima que for recente.
  defp bateria(%Aparelho{bateria_baixa_avisada: false} = anterior, nivel, true)
       when is_integer(nivel) and nivel <= @bateria_baixa do
    ainda_nao = from a in Aparelho, where: a.id == ^anterior.id and not a.bateria_baixa_avisada

    if mudou?(ainda_nao, bateria_baixa_avisada: true) do
      avisar(anterior, "está com #{nivel}% de bateria")
    end
  end

  defp bateria(%Aparelho{bateria_baixa_avisada: true} = anterior, nivel, _recente)
       when is_integer(nivel) and nivel >= @bateria_recuperada do
    mudou?(from(a in Aparelho, where: a.id == ^anterior.id), bateria_baixa_avisada: false)
  end

  defp bateria(_anterior, _nivel, _recente), do: :ok

  # Chegar e sair de verdade leva minutos. Aparelho que alterna posições para
  # disparar aviso atrás de aviso para de incomodar o grupo aqui; o estado dele
  # segue sendo atualizado.
  defp avisar(aparelho, texto) do
    if Limite.permitir?({:aviso, aparelho.id}, @avisos_por_janela, @janela_de_avisos_s),
      do: Mensagens.avisar_grupo(aparelho, texto)
  end

  defp mudou?(consulta, mudancas) do
    {quantos, _} = Repo.update_all(consulta, set: mudancas)
    quantos == 1
  end
end
