defmodule Farol.HistoricoTest do
  use Farol.DataCase, async: false

  import Farol.AcessoFixtures

  alias Farol.Acesso
  alias Farol.Acesso.Grupo
  alias Farol.Localizacao
  alias Farol.Localizacao.{Historico, Limpeza, Posicao}
  alias Farol.Percursos

  @agora ~U[2026-12-07 14:00:00.000000Z]

  defp posicao(quando, metros_ao_norte, estado \\ "em_veiculo") do
    %{
      "id" => Ecto.UUID.generate(),
      "registrada_em" => DateTime.to_iso8601(quando),
      "lat" => -30.5 + metros_ao_norte / 111_000,
      "lon" => -20.25,
      "precisao_m" => 8.0,
      "velocidade_ms" => 15.0,
      "estado" => estado
    }
  end

  # Dez minutos de viagem e duas posições de quem ficou parado na chegada: com
  # mais de dez minutos no lugar, o percurso está concluído.
  defp viagem(inicio) do
    for(i <- 0..60, do: posicao(DateTime.add(inicio, i * 10, :second), i * 150)) ++
      [
        posicao(DateTime.add(inicio, 900, :second), 9_000, "parado"),
        posicao(DateTime.add(inicio, 1_500, :second), 9_000, "parado")
      ]
  end

  test "trajeto do dia só para o próprio grupo, com intervalo limitado" do
    %{aparelho: de_a, chave: chave} = grupo_fixture("A")
    %{aparelho: outro_de_a} = entrar_fixture(chave)
    %{aparelho: de_b} = grupo_fixture("B")
    inicio = ~U[2026-12-07 12:00:00.000000Z]
    {:ok, _} = Localizacao.registrar_lote(de_a.id, viagem(inicio), @agora)

    de = ~U[2026-12-07 00:00:00Z]
    ate = ~U[2026-12-08 00:00:00Z]

    assert {:ok, [[-20.25, _], [-20.25, _]]} = Historico.trajeto(outro_de_a, de_a.id, de, ate)

    assert {:ok, []} =
             Historico.trajeto(de_a, de_a.id, ~U[2026-12-05 00:00:00Z], ~U[2026-12-06 00:00:00Z])

    assert {:error, :nao_encontrado} = Historico.trajeto(de_b, de_a.id, de, ate)
    assert {:error, :invalido} = Historico.trajeto(de_a, de_a.id, de, ~U[2026-12-20 00:00:00Z])
    assert [_] = Percursos.do_aparelho(outro_de_a, de_a.id, de, ate)
    assert [] = Percursos.do_aparelho(de_b, de_a.id, de, ate)
  end

  test "limpeza apaga posições, percursos e eventos além do prazo e mantém o resto" do
    %{aparelho: aparelho} = grupo_fixture()
    agora = DateTime.utc_now()

    {:ok, _} =
      Localizacao.registrar_lote(aparelho.id, viagem(DateTime.add(agora, -9 * 86_400, :second)))

    {:ok, _} =
      Localizacao.registrar_lote(aparelho.id, viagem(DateTime.add(agora, -3600, :second)))

    assert Repo.aggregate(Posicao, :count) == 126
    assert length(Percursos.listar(aparelho)) == 2

    # Dois dias depois, a viagem de nove dias atrás passou dos dez dias.
    depois = DateTime.add(agora, 2 * 86_400, :second)
    assert %{posicoes: 63, percursos: 1, eventos: 0, estados: 0} = Limpeza.executar(depois)

    assert Repo.aggregate(Posicao, :count) == 63
    assert length(Percursos.listar(aparelho)) == 1
    assert [_] = Acesso.eventos(aparelho)

    assert %{posicoes: 0, percursos: 0, eventos: 0, mensagens: 0} = Limpeza.executar(depois)
  end

  test "aparelho que parou de enviar perde a última coordenada guardada" do
    %{aparelho: aparelho} = grupo_fixture()

    {:ok, _} =
      Localizacao.registrar_lote(
        aparelho.id,
        viagem(DateTime.add(DateTime.utc_now(), -3600, :second))
      )

    assert %{aparelhos: [%{ultima_lat: lat}]} = Acesso.grupo_de(aparelho)
    assert is_float(lat)

    assert %{estados: 1} =
             Limpeza.executar(DateTime.add(DateTime.utc_now(), 11 * 86_400, :second))

    assert %{aparelhos: [%{ultima_lat: nil, visto_em: nil, lugar_id: nil}]} =
             Acesso.grupo_de(aparelho)
  end

  test "grupo que ficou sem aparelho é apagado quando não aceita mais ninguém" do
    %{grupo: vazio, aparelho: aparelho} = grupo_fixture("Vazio")
    %{grupo: em_uso} = grupo_fixture("Em uso")
    # Como ficava antes: o último aparelho saía e o grupo continuava no banco.
    Repo.delete!(aparelho)

    # Nas primeiras 24 horas o convite ainda vale: fica.
    assert %{grupos: 0} = Limpeza.executar()

    depois = DateTime.add(DateTime.utc_now(), 2 * 86_400, :second)
    assert %{grupos: 1} = Limpeza.executar(depois)

    refute Repo.get(Grupo, vazio.id)
    assert Repo.get(Grupo, em_uso.id)
  end

  test "o prazo nunca fica abaixo de sete dias" do
    Application.put_env(:farol, :dias_de_historico, 1)
    on_exit(fn -> Application.delete_env(:farol, :dias_de_historico) end)

    assert Limpeza.dias() == 7
  end

  test "tamanhos das tabelas" do
    assert %{"posicoes" => bytes, "percursos" => _, "eventos" => _} = Limpeza.tamanhos()
    assert bytes > 0
  end
end
