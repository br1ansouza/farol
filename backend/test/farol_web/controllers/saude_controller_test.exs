defmodule FarolWeb.SaudeControllerTest do
  use FarolWeb.ConnCase, async: true

  test "responde ok com o banco no ar", %{conn: conn} do
    conn = get(conn, ~p"/api/saude")

    assert json_response(conn, 200) == %{"status" => "ok"}
  end
end
