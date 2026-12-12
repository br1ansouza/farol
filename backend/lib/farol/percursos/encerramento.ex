defmodule Farol.Percursos.Encerramento do
  @moduledoc """
  Dá o percurso por encerrado quando o aparelho para e não manda mais nada.

  Parado, o aparelho desliga o GPS e passa a dar notícia só de vez em quando.
  Sem isto, o percurso só seria fechado na posição seguinte, que pode demorar
  uma hora. Aqui fica um despertador por aparelho com parada ainda por
  confirmar: quando o tempo de parada se completa em silêncio, os percursos
  dele são conferidos de novo.

  Os despertadores vivem em memória e somem quando o servidor reinicia. Por
  isso, ao subir, tudo que estava em andamento é conferido uma vez.
  """

  use GenServer

  alias Farol.Banco
  alias Farol.Percursos

  # Folga para a conferência cair depois do instante em que a parada se completa.
  @folga_ms 2_000
  @ao_subir_ms 30_000

  def start_link(opcoes), do: GenServer.start_link(__MODULE__, opcoes, name: __MODULE__)

  @doc """
  Marca a conferência do aparelho para daqui a `falta_s` segundos, no lugar da
  que estivesse marcada. Com `nil`, desmarca: não há parada esperando.
  """
  def agendar(aparelho_id, falta_s) when is_nil(falta_s) or is_integer(falta_s),
    do: GenServer.cast(__MODULE__, {:agendar, aparelho_id, falta_s})

  @impl true
  def init(opcoes) do
    Process.send_after(self(), :ao_subir, Keyword.get(opcoes, :ao_subir_ms, @ao_subir_ms))
    {:ok, %{folga_ms: Keyword.get(opcoes, :folga_ms, @folga_ms), despertadores: %{}}}
  end

  @impl true
  def handle_cast({:agendar, aparelho_id, falta_s}, estado) do
    {anterior, despertadores} = Map.pop(estado.despertadores, aparelho_id)
    if anterior, do: Process.cancel_timer(anterior)

    despertadores =
      if falta_s do
        espera_ms = falta_s * 1_000 + estado.folga_ms
        novo = Process.send_after(self(), {:conferir, aparelho_id}, espera_ms)
        Map.put(despertadores, aparelho_id, novo)
      else
        despertadores
      end

    {:noreply, %{estado | despertadores: despertadores}}
  end

  @impl true
  def handle_info({:conferir, aparelho_id}, estado) do
    conferir(aparelho_id)
    {:noreply, %{estado | despertadores: Map.delete(estado.despertadores, aparelho_id)}}
  end

  def handle_info(:ao_subir, estado) do
    # Fora deste processo: a primeira consulta pode esperar o banco acordar.
    em_segundo_plano(fn ->
      Banco.preparar()
      Enum.each(Percursos.em_andamento(), &conferir_e_anunciar/1)
    end)

    {:noreply, estado}
  end

  defp conferir(aparelho_id) do
    em_segundo_plano(fn ->
      Banco.preparar()
      conferir_e_anunciar(aparelho_id)
    end)
  end

  defp conferir_e_anunciar(aparelho_id) do
    aparelho_id |> Percursos.conferir() |> Percursos.anunciar()
  end

  # Uma conferência que falha aparece no log e não derruba os despertadores dos outros.
  defp em_segundo_plano(tarefa) do
    {:ok, _pid} = Task.Supervisor.start_child(Farol.Tarefas, tarefa)
    :ok
  end
end
