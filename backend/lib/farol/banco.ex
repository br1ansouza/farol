defmodule Farol.Banco do
  @moduledoc """
  Cuida das conexões com um banco que dorme.

  O banco hospedado suspende depois de alguns minutos sem consulta, e as
  conexões que o servidor mantinha abertas podem não valer mais quando ele
  volta. A primeira consulta em cada uma delas falharia no meio de uma
  requisição.

  Por isso, antes da primeira consulta depois de um tempo parado, cada conexão é
  testada uma vez. A que não vale mais é refeita aqui, e quem chamou só espera
  um pouco mais. Em um banco que nunca dorme o teste passa direto.
  """

  alias Farol.Repo

  @marca {__MODULE__, :ultimo_uso}
  # O banco dorme com cinco minutos sem consulta. Parado por menos que isso, as
  # conexões abertas ainda valem.
  @parado_ms 4 * 60_000
  @espera_ms 4_000

  @doc "Chamado uma vez, quando o servidor sobe."
  def iniciar do
    marca = :atomics.new(1, signed: true)
    :atomics.put(marca, 1, System.monotonic_time(:millisecond))
    :persistent_term.put(@marca, marca)
    :ok
  end

  @doc """
  Chamado antes da primeira consulta de cada requisição. Se o servidor ficou um
  tempo sem consultar o banco, testa as conexões antes de seguir.
  """
  def preparar(agora \\ System.monotonic_time(:millisecond)) do
    marca = :persistent_term.get(@marca)

    if agora - :atomics.get(marca, 1) > @parado_ms, do: testar_conexoes()

    :atomics.put(marca, 1, agora)
    :ok
  end

  # A conexão parada há mais tempo é sempre a próxima a ser entregue: uma consulta
  # por conexão passa por todas elas.
  defp testar_conexoes do
    quantas = Keyword.get(Repo.config(), :pool_size, 10)
    for _ <- 1..quantas, do: testar()
  end

  # Conexão que não vale mais falha aqui e é refeita; o erro não interessa a quem chamou.
  defp testar do
    Repo.query("SELECT 1", [], timeout: @espera_ms, log: false)
  rescue
    _ -> :erro
  catch
    _, _ -> :erro
  end
end
