defmodule FarolWeb.MensagemController do
  use FarolWeb, :controller

  alias Farol.Mensagens
  alias Phoenix.Socket.Broadcast

  action_fallback FarolWeb.FallbackController

  # Formato de eventos enviados pelo servidor: linha "data:" é aviso, linha ":" é comentário.
  @aviso "data: m\n\n"
  @pulso ": p\n\n"

  def create(conn, %{"para" => para, "texto" => texto}) do
    with {:ok, _mensagem} <- Mensagens.enviar(conn.assigns.aparelho, para, texto) do
      send_resp(conn, :no_content, "")
    end
  end

  def create(_conn, _params), do: {:error, :invalido}

  def pendentes(conn, _params) do
    json(conn, %{mensagens: Mensagens.buscar_pendentes(conn.assigns.aparelho)})
  end

  @doc """
  Fica aberta e avisa na hora em que chega recado para o aparelho. É o que faz
  a notificação aparecer em segundos com o celular bloqueado, sem serviço de
  push de terceiros.

  Só avisa: o texto o aparelho busca em `/api/mensagens/pendentes`. De tempos
  em tempos vai um pulso, para a conexão não ser cortada por ociosidade no
  caminho. Depois de alguns minutos a resposta termina e o aparelho abre outra.
  """
  def fluxo(conn, _params) do
    aparelho = conn.assigns.aparelho
    opcoes = Application.fetch_env!(:farol, :fluxo_de_recados)

    # Assina antes de olhar o banco: recado que chegar entre as duas coisas não se perde.
    :ok = Phoenix.PubSub.subscribe(Farol.PubSub, "caixa:#{aparelho.id}")
    # Por este tópico chega o aviso de que o aparelho foi removido do grupo.
    :ok = Phoenix.PubSub.subscribe(Farol.PubSub, "aparelho:#{aparelho.id}")

    conn =
      conn
      |> put_resp_content_type("text/event-stream")
      |> put_resp_header("x-accel-buffering", "no")
      |> send_chunked(200)

    inicio = if Mensagens.ha_pendentes?(aparelho), do: @aviso, else: @pulso
    fim = System.monotonic_time(:millisecond) + opcoes[:duracao_ms]

    escrever(conn, inicio, fim, opcoes[:pulso_ms])
  end

  defp transmitir(conn, fim, pulso_ms) do
    restante = fim - System.monotonic_time(:millisecond)

    if restante <= 0 do
      conn
    else
      receive do
        %Broadcast{event: "mensagem"} -> escrever(conn, @aviso, fim, pulso_ms)
        %Broadcast{event: "disconnect"} -> conn
      after
        min(pulso_ms, restante) -> escrever(conn, @pulso, fim, pulso_ms)
      end
    end
  end

  # Aparelho que foi embora só é percebido aqui, na hora de escrever.
  defp escrever(conn, texto, fim, pulso_ms) do
    case chunk(conn, texto) do
      {:ok, conn} -> transmitir(conn, fim, pulso_ms)
      {:error, _} -> conn
    end
  end
end
