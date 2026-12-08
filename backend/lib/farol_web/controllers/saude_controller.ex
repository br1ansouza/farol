defmodule FarolWeb.SaudeController do
  use FarolWeb, :controller

  # Diz só que o servidor está de pé, sem versão, ambiente nem consulta ao banco.
  # A hospedagem chama esta rota a cada poucos segundos, dia e noite: com uma
  # consulta em cada chamada o banco nunca ficaria ocioso.
  def show(conn, _params), do: json(conn, %{status: "ok"})
end
