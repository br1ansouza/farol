defmodule Farol.Memoria do
  @moduledoc """
  O que o servidor guarda em memória para não consultar o banco sem necessidade.

  Cada aparelho reabre o fluxo de recados a cada poucos minutos, dia e noite.
  Se cada reabertura consultasse o banco, ele nunca ficaria ocioso, e o banco
  hospedado cobra por hora acordado. Ficam aqui a identidade do aparelho que já
  assinou uma requisição e a resposta a "há recado esperando por ele?".

  Vive neste nó e some quando o servidor reinicia: o que faltar é lido do banco
  de novo.
  """

  use GenServer

  alias Farol.Acesso.Aparelho

  @aparelhos :farol_aparelhos_em_memoria
  @recados :farol_recados_pendentes
  # A remoção apaga a entrada na hora; a validade é só uma rede de segurança.
  @validade_s 6 * 60 * 60

  def start_link(opcoes), do: GenServer.start_link(__MODULE__, opcoes, name: __MODULE__)

  @doc """
  O aparelho guardado, só com o que identifica: id, grupo e chave pública.
  Nome, posição e o resto não ficam em memória.
  """
  def aparelho(id) do
    agora = System.os_time(:second)

    case :ets.lookup(@aparelhos, id) do
      [{^id, grupo_id, chave_publica, expira}] when expira > agora ->
        %Aparelho{id: id, grupo_id: grupo_id, chave_publica: chave_publica}

      _ ->
        nil
    end
  end

  def guardar_aparelho(%Aparelho{id: id, grupo_id: grupo_id, chave_publica: chave_publica}) do
    expira = System.os_time(:second) + @validade_s
    :ets.insert(@aparelhos, {id, grupo_id, chave_publica, expira})
    :ok
  end

  @doc "O aparelho saiu ou foi removido: nada dele continua guardado."
  def esquecer_aparelho(id) do
    :ets.delete(@aparelhos, id)
    :ets.delete(@recados, id)
    :ok
  end

  @doc "Se há recado esperando o aparelho: `true`, `false` ou `nil` quando ainda não se sabe."
  def recado_pendente(id) do
    case :ets.lookup(@recados, id) do
      [{^id, pendente}] -> pendente
      [] -> nil
    end
  end

  @doc "Chegou recado para o aparelho."
  def marcar_recado(id) do
    :ets.insert(@recados, {id, true})
    :ok
  end

  @doc "Volta a não saber: a próxima pergunta vai ao banco."
  def esquecer_recado(id) do
    :ets.delete(@recados, id)
    :ok
  end

  @doc """
  Guarda o que o banco respondeu, sem passar por cima de um recado que tenha
  chegado enquanto a consulta rodava.
  """
  def lembrar_recado(id, pendente) when is_boolean(pendente) do
    :ets.insert_new(@recados, {id, pendente})
    :ok
  end

  def zerar do
    :ets.delete_all_objects(@aparelhos)
    :ets.delete_all_objects(@recados)
    :ok
  end

  @impl true
  def init(_opcoes) do
    :ets.new(@aparelhos, [:named_table, :public, :set, read_concurrency: true])
    :ets.new(@recados, [:named_table, :public, :set, read_concurrency: true])
    agendar()
    {:ok, nil}
  end

  @impl true
  def handle_info(:limpar, estado) do
    agora = System.os_time(:second)
    :ets.select_delete(@aparelhos, [{{:_, :_, :_, :"$1"}, [{:<, :"$1", agora}], [true]}])
    agendar()
    {:noreply, estado}
  end

  defp agendar, do: Process.send_after(self(), :limpar, :timer.minutes(10))
end
