defmodule FarolWeb.SaudeControllerTest do
  use FarolWeb.ConnCase, async: false

  # A hospedagem chama a rota a cada poucos segundos: uma consulta em cada chamada
  # não deixaria o banco ficar ocioso.
  test "responde ok sem consultar o banco", %{conn: conn} do
    :telemetry.attach(
      "consultas-da-saude",
      [:farol, :repo, :query],
      &__MODULE__.avisar_consulta/4,
      self()
    )

    on_exit(fn -> :telemetry.detach("consultas-da-saude") end)

    conn = get(conn, ~p"/api/saude")

    assert json_response(conn, 200) == %{"status" => "ok"}
    refute_received :consulta_ao_banco
  end

  def avisar_consulta(_evento, _medidas, _metadados, processo) do
    send(processo, :consulta_ao_banco)
  end
end
