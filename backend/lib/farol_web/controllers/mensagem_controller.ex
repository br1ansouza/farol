defmodule FarolWeb.MensagemController do
  use FarolWeb, :controller

  require Logger

  alias Farol.Acesso.Limite
  alias Farol.Mensagens
  alias Phoenix.Socket.Broadcast

  action_fallback FarolWeb.FallbackController

  # Formato de eventos enviados pelo servidor: linha "data:" é aviso, linha ":" é comentário.
  @aviso "data: m\n\n"
  @pulso ": p\n\n"
  # Cada fluxo dura minutos e o app mantém um só. Com a rede caindo ele reabre
  # com recuo de 5 s em diante; acima disto é alguém empilhando conexões.
  @fluxos_por_minuto 20

  def create(conn, %{"para" => para, "texto" => texto}) do
    with {:ok, mensagem} <- Mensagens.enviar(conn.assigns.aparelho, para, texto) do
      Logger.info("recado enviado: #{curto(mensagem.de_id)} para #{curto(mensagem.para_id)}")
      send_resp(conn, :no_content, "")
    end
  end

  def create(_conn, _params), do: {:error, :invalido}

  def pendentes(conn, _params) do
    aparelho = conn.assigns.aparelho
    mensagens = Mensagens.buscar_pendentes(aparelho)

    if mensagens != [] do
      Logger.info("recados entregues: #{length(mensagens)} a #{curto(aparelho.id)}")
    end

    json(conn, %{mensagens: mensagens})
  end

  # O log diz que um recado saiu e chegou, para conferir a entrega; nunca o texto.
  defp curto(id), do: String.slice(id, 0, 8)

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

    if Limite.permitir?({:fluxo, aparelho.id}, @fluxos_por_minuto, 60),
      do: abrir_fluxo(conn, aparelho),
      else: {:error, :muitas_tentativas}
  end

  defp abrir_fluxo(conn, aparelho) do
    opcoes = Application.fetch_env!(:farol, :fluxo_de_recados)
    # Pelo segundo tópico chega o aviso de que o aparelho foi removido do grupo.
    topicos = ["caixa:#{aparelho.id}", "aparelho:#{aparelho.id}"]

    # O processo que atende a conexão atende também as requisições seguintes dela.
    # Assinatura que sobrasse de um fluxo anterior faria o mesmo aviso sair repetido.
    desassinar(topicos)
    # Assina antes de olhar o banco: recado que chegar entre as duas coisas não se perde.
    Enum.each(topicos, &Phoenix.PubSub.subscribe(Farol.PubSub, &1))
    Logger.info("fluxo de recados aberto: #{curto(aparelho.id)}")

    try do
      conn =
        conn
        |> put_resp_content_type("text/event-stream")
        |> put_resp_header("x-accel-buffering", "no")
        |> send_chunked(200)

      inicio = if Mensagens.ha_pendentes?(aparelho), do: @aviso, else: @pulso
      fim = System.monotonic_time(:millisecond) + opcoes[:duracao_ms]

      escrever(conn, inicio, fim, opcoes[:pulso_ms])
    after
      desassinar(topicos)
    end
  end

  defp desassinar(topicos) do
    Enum.each(topicos, &Phoenix.PubSub.unsubscribe(Farol.PubSub, &1))
    esvaziar()
  end

  # Tira da fila do processo os avisos que ninguém mais vai ler.
  defp esvaziar do
    receive do
      %Broadcast{} -> esvaziar()
    after
      0 -> :ok
    end
  end

  # Vários recados de uma vez viram um aviso só: a busca traz todos.
  defp juntar_avisos do
    receive do
      %Broadcast{event: "mensagem"} -> juntar_avisos()
    after
      0 -> :ok
    end
  end

  defp transmitir(conn, fim, pulso_ms) do
    restante = fim - System.monotonic_time(:millisecond)

    if restante <= 0 do
      conn
    else
      receive do
        %Broadcast{event: "mensagem"} ->
          juntar_avisos()
          escrever(conn, @aviso, fim, pulso_ms)

        %Broadcast{event: "disconnect"} ->
          conn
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
