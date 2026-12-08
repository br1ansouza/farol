defmodule Farol.BancoTest do
  use Farol.DataCase, async: false

  alias Farol.Banco

  setup do
    :telemetry.attach(
      "consultas-do-banco",
      [:farol, :repo, :query],
      &__MODULE__.avisar_consulta/4,
      self()
    )

    on_exit(fn -> :telemetry.detach("consultas-do-banco") end)
  end

  def avisar_consulta(_evento, _medidas, _metadados, processo) do
    send(processo, :consulta_ao_banco)
  end

  test "com uso recente não testa nada; depois de um tempo parado, testa cada conexão" do
    agora = System.monotonic_time(:millisecond)

    # Acerta a marca de último uso, o que quer que os outros testes tenham deixado.
    assert :ok = Banco.preparar(agora)
    esvaziar()

    assert :ok = Banco.preparar(agora + 60_000)
    refute_received :consulta_ao_banco

    assert :ok = Banco.preparar(agora + 6 * 60_000)

    for _ <- 1..Repo.config()[:pool_size] do
      assert_received :consulta_ao_banco
    end

    refute_received :consulta_ao_banco

    # Testou agora: a chamada seguinte segue direto.
    assert :ok = Banco.preparar(agora + 7 * 60_000)
    refute_received :consulta_ao_banco
  end

  defp esvaziar do
    receive do
      :consulta_ao_banco -> esvaziar()
    after
      0 -> :ok
    end
  end
end
