defmodule Farol.Acesso.Limite do
  @moduledoc """
  Conta tentativas por chave numa janela fixa, em ETS. `update_counter` é
  atômico, então requisições simultâneas não escapam da contagem.

  O contador vive neste nó. Com mais de um nó, o limite efetivo se multiplica;
  hoje o servidor roda em um só.
  """

  use GenServer

  @tabela :farol_limites
  @vistas :farol_assinaturas_vistas

  def start_link(opcoes), do: GenServer.start_link(__MODULE__, opcoes, name: __MODULE__)

  @doc """
  Registra uma tentativa e diz se ela ainda cabe no limite da janela. `peso` é
  quanto a tentativa consome: um lote conta pelo número de itens.
  """
  @spec permitir?(term(), pos_integer(), pos_integer(), pos_integer()) :: boolean()
  def permitir?(chave, maximo, janela_s, peso \\ 1) do
    janela = div(System.os_time(:second), janela_s)
    expira = (janela + 1) * janela_s

    :ets.update_counter(@tabela, {chave, janela}, {2, peso}, {{chave, janela}, 0, expira}) <=
      maximo
  end

  @doc "Conta uma ocorrência sem decidir nada. Usado para falhas que só bloqueiam em conjunto."
  @spec registrar(term(), pos_integer()) :: :ok
  def registrar(chave, janela_s) do
    janela = div(System.os_time(:second), janela_s)
    expira = (janela + 1) * janela_s
    :ets.update_counter(@tabela, {chave, janela}, {2, 1}, {{chave, janela}, 0, expira})
    :ok
  end

  @doc "Diz se as ocorrências registradas na janela atual já chegaram ao máximo, sem contar mais uma."
  @spec bloqueado?(term(), pos_integer(), pos_integer()) :: boolean()
  def bloqueado?(chave, maximo, janela_s) do
    janela = div(System.os_time(:second), janela_s)

    case :ets.lookup(@tabela, {chave, janela}) do
      [{_, contagem, _}] -> contagem >= maximo
      [] -> false
    end
  end

  @doc "Verdadeiro só na primeira vez que o identificador aparece dentro da validade dele."
  @spec primeira_vez?(term(), pos_integer()) :: boolean()
  def primeira_vez?(identificador, validade_s) do
    :ets.insert_new(@vistas, {identificador, System.os_time(:second) + validade_s})
  end

  def zerar do
    :ets.delete_all_objects(@tabela)
    :ets.delete_all_objects(@vistas)
    :ok
  end

  @impl true
  def init(_opcoes) do
    :ets.new(@tabela, [:named_table, :public, :set, write_concurrency: true])
    :ets.new(@vistas, [:named_table, :public, :set, write_concurrency: true])
    agendar()
    {:ok, nil}
  end

  @impl true
  def handle_info(:limpar, estado) do
    agora = System.os_time(:second)
    :ets.select_delete(@tabela, [{{:_, :_, :"$1"}, [{:<, :"$1", agora}], [true]}])
    :ets.select_delete(@vistas, [{{:_, :"$1"}, [{:<, :"$1", agora}], [true]}])
    agendar()
    {:noreply, estado}
  end

  defp agendar, do: Process.send_after(self(), :limpar, :timer.minutes(1))
end
