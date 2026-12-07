defmodule FarolWeb.GrupoChannelTest do
  use FarolWeb.ChannelCase, async: false

  import Farol.AcessoFixtures

  alias Farol.Acesso
  alias Farol.Localizacao
  alias FarolWeb.AparelhoSocket

  defp conectar(aparelho) do
    connect(AparelhoSocket, %{"token" => AparelhoSocket.token_para(aparelho)})
  end

  defp posicao(extra \\ %{}) do
    Map.merge(
      %{
        "id" => Ecto.UUID.generate(),
        "registrada_em" => DateTime.utc_now() |> DateTime.to_iso8601(),
        "lat" => -30.5,
        "lon" => -20.25,
        "precisao_m" => 12.0,
        "velocidade_ms" => 13.4,
        "estado" => "em_veiculo",
        "bateria" => 81
      },
      extra
    )
  end

  test "socket recusa token ausente, inválido e de aparelho removido" do
    %{aparelho: dono, chave: chave} = grupo_fixture()
    %{aparelho: visita} = entrar_fixture(chave)
    token = AparelhoSocket.token_para(visita)

    assert :error = connect(AparelhoSocket, %{})
    assert :error = connect(AparelhoSocket, %{"token" => "inventado"})

    :ok = Acesso.remover_aparelho(dono, visita.id)
    assert :error = connect(AparelhoSocket, %{"token" => token})
  end

  test "o token do socket abre uma conexão só" do
    %{aparelho: aparelho} = grupo_fixture()
    token = AparelhoSocket.token_para(aparelho)

    assert {:ok, _} = connect(AparelhoSocket, %{"token" => token})
    assert :error = connect(AparelhoSocket, %{"token" => token})
  end

  test "cada aparelho só entra na própria caixa de recados e é avisado quando chega um" do
    %{aparelho: de, chave: chave} = grupo_fixture()
    %{aparelho: para} = entrar_fixture(chave)
    {:ok, socket} = conectar(para)

    assert {:error, _} = subscribe_and_join(socket, "caixa:#{de.id}")
    assert {:ok, _, _} = subscribe_and_join(socket, "caixa:#{para.id}")

    {:ok, _} = Farol.Mensagens.enviar(de, para.id, "oi 👋")
    # O aviso não carrega o texto: o conteúdo só sai em requisição assinada.
    assert_push "mensagem", aviso
    assert aviso == %{}
  end

  test "aparelho só entra no tópico do próprio grupo" do
    %{aparelho: de_a} = grupo_fixture("A")
    %{aparelho: de_b} = grupo_fixture("B")
    {:ok, socket} = conectar(de_a)

    assert {:ok, _, _} = subscribe_and_join(socket, "grupo:#{de_a.grupo_id}")
    assert {:error, _} = subscribe_and_join(socket, "grupo:#{de_b.grupo_id}")
  end

  test "posição nova chega para o grupo e não para os outros" do
    %{aparelho: de_a, chave: chave_a} = grupo_fixture("A")
    %{aparelho: outro_de_a} = entrar_fixture(chave_a)
    %{aparelho: de_b} = grupo_fixture("B")

    {:ok, socket_a} = conectar(outro_de_a)
    {:ok, _, _} = subscribe_and_join(socket_a, "grupo:#{de_a.grupo_id}")

    {:ok, _} = Localizacao.registrar_lote(de_b.id, [posicao()])
    refute_push "estado", _

    {:ok, _} = Localizacao.registrar_lote(de_a.id, [posicao()])
    id = de_a.id
    assert_push "estado", %{id: ^id, estado: "em_veiculo", bateria: 81, lat: -30.5}
  end

  test "pausar aparece para o grupo e uma posição nova desfaz a pausa" do
    %{aparelho: aparelho, chave: chave} = grupo_fixture()
    %{aparelho: outro} = entrar_fixture(chave)
    {:ok, socket} = conectar(outro)
    {:ok, _, _} = subscribe_and_join(socket, "grupo:#{aparelho.grupo_id}")

    pausado? = fn ->
      Enum.find(Acesso.grupo_de(outro).aparelhos, &(&1.id == aparelho.id)).pausado
    end

    :ok = Localizacao.Estado.pausar(aparelho, true)
    id = aparelho.id
    assert_push "pausa", %{id: ^id, pausado: true}
    assert pausado?.()

    {:ok, _} = Localizacao.registrar_lote(aparelho.id, [posicao()])
    refute pausado?.()
  end

  test "lote atrasado não sobrescreve o estado mais novo" do
    %{aparelho: aparelho} = grupo_fixture()
    agora = DateTime.utc_now()
    antes = DateTime.add(agora, -3600, :second)

    {:ok, _} = Localizacao.registrar_lote(aparelho.id, [posicao(%{"estado" => "parado"})])

    {:ok, _} =
      Localizacao.registrar_lote(aparelho.id, [
        posicao(%{"estado" => "em_veiculo", "registrada_em" => DateTime.to_iso8601(antes)})
      ])

    assert %{aparelhos: [%{ultimo_estado: "parado"}]} = Acesso.grupo_de(aparelho)
  end

  test "remover o aparelho manda derrubar o socket dele na hora" do
    %{aparelho: dono, chave: chave} = grupo_fixture()
    %{aparelho: visita} = entrar_fixture(chave)
    {:ok, socket} = conectar(visita)
    # O teste faz o papel do transporte: é ele quem recebe a ordem de fechar a conexão.
    @endpoint.subscribe(AparelhoSocket.id(socket))

    :ok = Acesso.remover_aparelho(dono, visita.id)

    topico = "aparelho:#{visita.id}"
    assert_receive %Phoenix.Socket.Broadcast{event: "disconnect", topic: ^topico}
  end

  test "o canal não aceita mensagem do aparelho" do
    %{aparelho: aparelho} = grupo_fixture()
    {:ok, socket} = conectar(aparelho)
    {:ok, _, canal} = subscribe_and_join(socket, "grupo:#{aparelho.grupo_id}")
    Process.unlink(canal.channel_pid)
    monitor = Process.monitor(canal.channel_pid)

    push(canal, "estado", %{"lat" => 1})

    assert_receive {:DOWN, ^monitor, :process, _, _}, 1_000
  end
end
