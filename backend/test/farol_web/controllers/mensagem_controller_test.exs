defmodule FarolWeb.MensagemControllerTest do
  use FarolWeb.ConnCase, async: false

  import Farol.AcessoFixtures

  alias Farol.Acesso
  alias Farol.Acesso.Limite
  alias Farol.Mensagens

  setup do
    Limite.zerar()
    dono = grupo_fixture()
    %{dono: dono, visita: entrar_fixture(dono.chave, "Visita")}
  end

  test "envia e o destinatário busca uma vez", %{conn: conn, dono: dono, visita: visita} do
    corpo = %{"para" => visita.aparelho.id, "texto" => "Te amo ❤️"}
    assert conn |> requisitar(dono, :post, "/api/mensagens", corpo) |> response(204)

    recebidas =
      build_conn() |> requisitar(visita, :get, "/api/mensagens/pendentes") |> json_response(200)

    assert [%{"texto" => "Te amo ❤️", "de" => "Primeiro"}] = recebidas["mensagens"]

    de_novo =
      build_conn() |> requisitar(visita, :get, "/api/mensagens/pendentes") |> json_response(200)

    assert de_novo["mensagens"] == []
  end

  test "o fluxo avisa do recado que já esperava e do que chega depois", %{
    conn: conn,
    dono: dono,
    visita: visita
  } do
    {:ok, _} = Mensagens.enviar(dono.aparelho, visita.aparelho.id, "Oi 👋")

    # Chega com o fluxo já aberto. O fluxo roda neste processo, então o envio vai em outro.
    depois =
      Task.async(fn ->
        Process.sleep(300)
        Mensagens.enviar(dono.aparelho, visita.aparelho.id, "Tudo bem?")
      end)

    resposta = requisitar(conn, visita, :get, "/api/mensagens/fluxo")
    assert {:ok, _} = Task.await(depois)

    assert ["text/event-stream" <> _] = get_resp_header(resposta, "content-type")
    corpo = response(resposta, 200)
    # Um aviso logo na abertura, outro quando o segundo recado chegou, e pulsos no meio.
    assert String.starts_with?(corpo, "data: m\n\n")
    assert length(String.split(corpo, "data: m\n\n")) == 3
    assert corpo =~ ": p\n\n"

    # O fluxo só avisa: os recados continuam esperando a busca.
    recebidas =
      build_conn() |> requisitar(visita, :get, "/api/mensagens/pendentes") |> json_response(200)

    assert [%{"texto" => "Oi 👋"}, %{"texto" => "Tudo bem?"}] = recebidas["mensagens"]
  end

  test "fluxo aberto de novo na mesma conexão avisa uma vez só", %{dono: dono, visita: visita} do
    padrao = Application.fetch_env!(:farol, :fluxo_de_recados)
    on_exit(fn -> Application.put_env(:farol, :fluxo_de_recados, padrao) end)

    # O servidor reaproveita o processo da conexão para a requisição seguinte. Aqui o
    # processo do teste atende três fluxos: a assinatura dos dois primeiros não pode sobrar.
    Application.put_env(:farol, :fluxo_de_recados, duracao_ms: 200, pulso_ms: 100)

    for _ <- 1..2 do
      assert build_conn() |> requisitar(visita, :get, "/api/mensagens/fluxo") |> response(200)
    end

    Application.put_env(:farol, :fluxo_de_recados, duracao_ms: 1_500, pulso_ms: 100)

    depois =
      Task.async(fn ->
        Process.sleep(300)
        Mensagens.enviar(dono.aparelho, visita.aparelho.id, "Oi 👋")
      end)

    corpo = build_conn() |> requisitar(visita, :get, "/api/mensagens/fluxo") |> response(200)
    assert {:ok, _} = Task.await(depois)

    assert length(String.split(corpo, "data: m\n\n")) == 2

    # Fechado o fluxo, o processo não fica com aviso guardado para a próxima requisição.
    {:ok, _} = Mensagens.enviar(dono.aparelho, visita.aparelho.id, "Tudo bem?")
    refute_received %Phoenix.Socket.Broadcast{}
  end

  test "o fluxo exige assinatura e termina quando o aparelho é removido", %{
    conn: conn,
    dono: dono,
    visita: visita
  } do
    assert conn |> get("/api/mensagens/fluxo") |> json_response(401)

    # Prazo longo de propósito: se o fluxo terminar logo, foi pela remoção.
    padrao = Application.fetch_env!(:farol, :fluxo_de_recados)
    Application.put_env(:farol, :fluxo_de_recados, duracao_ms: 10_000, pulso_ms: 100)
    on_exit(fn -> Application.put_env(:farol, :fluxo_de_recados, padrao) end)

    remocao =
      Task.async(fn ->
        Process.sleep(200)
        Acesso.remover_aparelho(dono.aparelho, visita.aparelho.id)
      end)

    antes = System.monotonic_time(:millisecond)
    resposta = requisitar(build_conn(), visita, :get, "/api/mensagens/fluxo")
    assert :ok = Task.await(remocao)

    assert response(resposta, 200) =~ ": p\n\n"
    assert System.monotonic_time(:millisecond) - antes < 5_000
  end

  test "reabrir o fluxo não consulta o banco", %{visita: visita} do
    fluxo_curto()

    # A primeira abertura lê o aparelho e os recados pendentes; as seguintes usam a memória.
    assert build_conn() |> requisitar(visita, :get, "/api/mensagens/fluxo") |> response(200)

    :telemetry.attach(
      "consultas-do-fluxo",
      [:farol, :repo, :query],
      &__MODULE__.avisar_consulta/4,
      self()
    )

    on_exit(fn -> :telemetry.detach("consultas-do-fluxo") end)

    corpo = build_conn() |> requisitar(visita, :get, "/api/mensagens/fluxo") |> response(200)

    assert String.starts_with?(corpo, ": p\n\n")
    refute_received :consulta_ao_banco
  end

  test "recado que chega com o fluxo fechado é avisado na reabertura, sem ir ao banco", %{
    dono: dono,
    visita: visita
  } do
    fluxo_curto()

    assert build_conn() |> requisitar(visita, :get, "/api/mensagens/fluxo") |> response(200)
    {:ok, _} = Mensagens.enviar(dono.aparelho, visita.aparelho.id, "Oi 👋")

    corpo = build_conn() |> requisitar(visita, :get, "/api/mensagens/fluxo") |> response(200)
    assert String.starts_with?(corpo, "data: m\n\n")

    # Buscou: a reabertura seguinte volta a não ter o que avisar.
    assert [_] = Mensagens.buscar_pendentes(visita.aparelho)

    corpo = build_conn() |> requisitar(visita, :get, "/api/mensagens/fluxo") |> response(200)
    refute corpo =~ "data: m"
  end

  test "fluxo que precisa do banco depois de um tempo parado testa as conexões antes", %{
    visita: visita
  } do
    fluxo_curto()
    # Servidor recém-iniciado e banco parado há dez minutos.
    Farol.Memoria.zerar()
    Farol.Banco.preparar(System.monotonic_time(:millisecond) - 10 * 60_000)

    :telemetry.attach(
      "testes-de-conexao",
      [:farol, :repo, :query],
      &__MODULE__.avisar_teste_de_conexao/4,
      self()
    )

    on_exit(fn -> :telemetry.detach("testes-de-conexao") end)

    assert build_conn() |> requisitar(visita, :get, "/api/mensagens/fluxo") |> response(200)

    for _ <- 1..Farol.Repo.config()[:pool_size] do
      assert_received :teste_de_conexao
    end
  end

  test "aparelho removido não reabre o fluxo com o que ficou em memória", %{
    dono: dono,
    visita: visita
  } do
    fluxo_curto()

    assert build_conn() |> requisitar(visita, :get, "/api/mensagens/fluxo") |> response(200)
    assert :ok = Acesso.remover_aparelho(dono.aparelho, visita.aparelho.id)

    assert build_conn() |> requisitar(visita, :get, "/api/mensagens/fluxo") |> json_response(401)
  end

  test "destino de outro grupo responde 404 e corpo inválido 422", %{conn: conn, dono: dono} do
    outro = grupo_fixture("Outro")

    assert conn
           |> requisitar(dono, :post, "/api/mensagens", %{
             "para" => outro.aparelho.id,
             "texto" => "Oi 👋"
           })
           |> json_response(404)

    assert build_conn()
           |> requisitar(dono, :post, "/api/mensagens", %{"texto" => "Oi 👋"})
           |> json_response(422)
  end

  def avisar_consulta(_evento, _medidas, _metadados, processo) do
    send(processo, :consulta_ao_banco)
  end

  def avisar_teste_de_conexao(_evento, _medidas, %{query: "SELECT 1"}, processo) do
    send(processo, :teste_de_conexao)
  end

  def avisar_teste_de_conexao(_evento, _medidas, _metadados, _processo), do: :ok

  defp fluxo_curto do
    padrao = Application.fetch_env!(:farol, :fluxo_de_recados)
    Application.put_env(:farol, :fluxo_de_recados, duracao_ms: 200, pulso_ms: 100)
    on_exit(fn -> Application.put_env(:farol, :fluxo_de_recados, padrao) end)
  end

  test "abrir fluxo demais no mesmo minuto é recusado, só para aquele aparelho", %{
    dono: dono,
    visita: visita
  } do
    for _ <- 1..20, do: Limite.permitir?({:fluxo, visita.aparelho.id}, 20, 60)

    assert build_conn() |> requisitar(visita, :get, "/api/mensagens/fluxo") |> json_response(429)
    assert build_conn() |> requisitar(dono, :get, "/api/mensagens/fluxo") |> response(200)
  end

  test "pedir token de socket demais no mesmo minuto é recusado", %{dono: dono, visita: visita} do
    for _ <- 1..20 do
      assert build_conn() |> requisitar(visita, :post, "/api/socket") |> json_response(200)
    end

    assert build_conn() |> requisitar(visita, :post, "/api/socket") |> json_response(429)
    assert build_conn() |> requisitar(dono, :post, "/api/socket") |> json_response(200)
  end
end
