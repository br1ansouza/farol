defmodule FarolWeb.PercursoControllerTest do
  use FarolWeb.ConnCase, async: true

  import Farol.AcessoFixtures

  alias Farol.Localizacao
  alias Farol.Localizacao.Posicao
  alias Farol.Repo

  @inicio ~U[2026-12-07 12:00:00.000000Z]
  @agora ~U[2026-12-07 14:00:00.000000Z]
  @dia "de=2026-12-07T00%3A00%3A00Z&ate=2026-12-08T00%3A00%3A00Z"

  # Dez minutos a 15 m/s rumo ao norte, em coordenadas inventadas no Atlântico.
  defp viagem(aparelho) do
    posicoes =
      for i <- 0..120 do
        %{
          "id" => Ecto.UUID.generate(),
          "registrada_em" =>
            @inicio |> DateTime.add(i * 5_000 + 137, :millisecond) |> DateTime.to_iso8601(),
          "lat" => -30.5 + i * 75 / 111_195.08,
          "lon" => -20.25,
          "precisao_m" => 8.0,
          "velocidade_ms" => 15.0,
          "estado" => "em_veiculo"
        }
      end

    {:ok, _} = Localizacao.registrar_lote(aparelho.id, posicoes, @agora)
  end

  defp recebida_ha_onze_minutos do
    Repo.update_all(Posicao,
      set: [inserted_at: DateTime.add(DateTime.utc_now(), -11 * 60, :second)]
    )
  end

  test "o histórico do dia traz o percurso em andamento, com o traçado", %{conn: conn} do
    dono = grupo_fixture()
    viagem(dono.aparelho)

    conn = requisitar(conn, dono, :get, "/api/aparelhos/#{dono.aparelho.id}/historico?#{@dia}")

    assert %{"percursos" => [percurso], "dias" => 10} = json_response(conn, 200)
    assert percurso["em_andamento"] == true
    assert percurso["fim_em"] == nil
    assert percurso["modo"] == "veiculo"
    assert_in_delta percurso["distancia_m"], 9_000, 50
    assert [[-20.25, _], [-20.25, _]] = percurso["pontos"]
  end

  test "o feed só lista percurso concluído, e ler fecha o de quem parou em silêncio", %{
    conn: conn
  } do
    dono = grupo_fixture()
    viagem(dono.aparelho)

    assert %{"percursos" => []} =
             conn |> requisitar(dono, :get, "/api/percursos") |> json_response(200)

    recebida_ha_onze_minutos()

    assert %{"percursos" => [percurso]} =
             conn |> requisitar(dono, :get, "/api/percursos") |> json_response(200)

    assert percurso["aparelho_id"] == dono.aparelho.id
    assert percurso["duracao_s"] == 600

    conn = requisitar(conn, dono, :get, "/api/aparelhos/#{dono.aparelho.id}/historico?#{@dia}")
    assert %{"percursos" => [%{"em_andamento" => false}]} = json_response(conn, 200)
  end

  test "por período, lista os percursos do grupo que começaram nele", %{conn: conn} do
    dono = grupo_fixture("A")
    de_fora = grupo_fixture("B")
    viagem(dono.aparelho)
    recebida_ha_onze_minutos()

    assert %{"percursos" => [percurso]} =
             conn |> requisitar(dono, :get, "/api/percursos?#{@dia}") |> json_response(200)

    assert percurso["aparelho"] == "Primeiro"
    assert_in_delta percurso["distancia_m"], 9_000, 50

    outro_dia = "de=2026-12-08T00%3A00%3A00Z&ate=2026-12-09T00%3A00%3A00Z"

    assert %{"percursos" => []} =
             conn |> requisitar(dono, :get, "/api/percursos?#{outro_dia}") |> json_response(200)

    assert %{"percursos" => []} =
             conn |> requisitar(de_fora, :get, "/api/percursos?#{@dia}") |> json_response(200)

    invertido = "de=2026-12-08T00%3A00%3A00Z&ate=2026-12-07T00%3A00%3A00Z"
    assert conn |> requisitar(dono, :get, "/api/percursos?#{invertido}") |> json_response(422)
  end

  test "histórico e traçado de outro grupo respondem como inexistentes", %{conn: conn} do
    dono = grupo_fixture("A")
    de_fora = grupo_fixture("B")
    viagem(dono.aparelho)
    recebida_ha_onze_minutos()

    %{"percursos" => [%{"id" => id}]} =
      conn |> requisitar(dono, :get, "/api/percursos") |> json_response(200)

    caminho = "/api/aparelhos/#{dono.aparelho.id}/historico?#{@dia}"
    assert conn |> requisitar(de_fora, :get, caminho) |> json_response(404)
    assert conn |> requisitar(de_fora, :get, "/api/percursos/#{id}/tracado") |> json_response(404)

    assert %{"percursos" => []} =
             conn |> requisitar(de_fora, :get, "/api/percursos") |> json_response(200)
  end
end
