defmodule Farol.Percursos.EncerramentoTest do
  # Em série: a conferência roda em outro processo, que usa a conexão do teste.
  use Farol.DataCase, async: false

  import Farol.AcessoFixtures

  alias Farol.Localizacao
  alias Farol.Localizacao.Posicao
  alias Farol.Percursos
  alias Farol.Percursos.Encerramento

  @inicio ~U[2026-12-07 12:00:00.000000Z]
  @agora ~U[2026-12-07 14:00:00.000000Z]

  # Dez minutos a 15 m/s rumo ao norte, que o servidor recebeu há onze minutos.
  defp viagem_recebida_ha_onze_minutos(aparelho) do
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
    ha_onze_minutos = DateTime.add(DateTime.utc_now(), -11 * 60, :second)
    Repo.update_all(Posicao, set: [inserted_at: ha_onze_minutos])
  end

  test "a conferência marcada encerra o percurso de quem parou em silêncio e avisa o grupo" do
    %{aparelho: aparelho} = grupo_fixture()
    FarolWeb.Endpoint.subscribe("grupo:#{aparelho.grupo_id}")
    viagem_recebida_ha_onze_minutos(aparelho)
    assert Percursos.listar(aparelho) == []

    start_supervised!({Encerramento, ao_subir_ms: :timer.hours(1), folga_ms: 0})
    Encerramento.agendar(aparelho.id, 0)

    assert_receive %Phoenix.Socket.Broadcast{event: "percurso", payload: %{id: id}}, 2_000
    assert [{%{id: ^id}, _}] = Percursos.listar(aparelho)
  end

  test "ao subir, confere o que ficou em andamento" do
    %{aparelho: aparelho} = grupo_fixture()
    FarolWeb.Endpoint.subscribe("grupo:#{aparelho.grupo_id}")
    viagem_recebida_ha_onze_minutos(aparelho)

    start_supervised!({Encerramento, ao_subir_ms: 0})

    assert_receive %Phoenix.Socket.Broadcast{event: "percurso"}, 2_000
    assert [_] = Percursos.listar(aparelho)
  end

  test "desmarcar cancela a conferência" do
    %{aparelho: aparelho} = grupo_fixture()
    FarolWeb.Endpoint.subscribe("grupo:#{aparelho.grupo_id}")
    viagem_recebida_ha_onze_minutos(aparelho)

    encerramento = start_supervised!({Encerramento, ao_subir_ms: :timer.hours(1), folga_ms: 50})
    Encerramento.agendar(aparelho.id, 0)
    Encerramento.agendar(aparelho.id, nil)
    # Garante que os dois pedidos foram atendidos antes de esperar.
    :sys.get_state(encerramento)

    refute_receive %Phoenix.Socket.Broadcast{event: "percurso"}, 200
    assert Percursos.listar(aparelho) == []
  end

  test "sem o processo de pé, marcar não faz nada" do
    assert Encerramento.agendar(Ecto.UUID.generate(), 30) == :ok
  end
end
