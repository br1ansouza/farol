defmodule Farol.Localizacao.Limpeza do
  @moduledoc """
  Apaga, uma vez por dia, o que passou do prazo de histórico: posições,
  percursos, eventos do grupo e o último estado de aparelhos que pararam de
  enviar. Grupo que ficou sem aparelho sai inteiro, com os lugares dele. Nada
  de localização fica guardado no servidor além disso.
  """

  use GenServer

  import Ecto.Query

  alias Farol.Acesso.{Aparelho, Evento, Grupo}
  alias Farol.Banco
  alias Farol.Localizacao.Posicao
  alias Farol.Mensagens
  alias Farol.Percursos.Percurso
  alias Farol.Repo

  require Logger

  @intervalo :timer.hours(24)
  @padrao_de_dias 10
  @minimo_de_dias 7

  def start_link(opcoes), do: GenServer.start_link(__MODULE__, opcoes, name: __MODULE__)

  @doc "Dias de histórico guardados. Configurável, nunca menos que o mínimo."
  def dias do
    max(Application.get_env(:farol, :dias_de_historico, @padrao_de_dias), @minimo_de_dias)
  end

  @doc "Apaga o que venceu e devolve quantas linhas saíram de cada tabela."
  def executar(agora \\ DateTime.utc_now()) do
    limite = DateTime.add(agora, -dias() * 86_400, :second)

    {posicoes, _} = Repo.delete_all(from p in Posicao, where: p.registrada_em < ^limite)
    {percursos, _} = Repo.delete_all(from p in Percurso, where: p.ultima_posicao_em < ^limite)
    {eventos, _} = Repo.delete_all(from e in Evento, where: e.inserted_at < ^limite)

    # Aparelho que parou de enviar não fica com a última coordenada guardada para sempre.
    {estados, _} =
      Repo.update_all(from(a in Aparelho, where: a.visto_em < ^limite),
        set: [
          visto_em: nil,
          ultima_lat: nil,
          ultima_lon: nil,
          ultima_precisao_m: nil,
          ultima_velocidade_ms: nil,
          ultimo_estado: nil,
          estado_desde: nil,
          ultima_bateria: nil,
          lugar_id: nil,
          lugar_desde: nil,
          permanencia_avisada_dias: 0,
          lugar_avisado_id: nil,
          bateria_baixa_avisada: false
        ]
      )

    # Grupo sem aparelho e que não aceita mais ninguém: ninguém volta a ver o que
    # está nele, e os lugares guardam coordenada de casa e de trabalho.
    {grupos, _} =
      Repo.delete_all(
        from g in Grupo,
          where: g.trancado or g.tranca_sozinho_em < ^agora,
          where: g.id not in subquery(from a in Aparelho, select: a.grupo_id)
      )

    %{
      posicoes: posicoes,
      percursos: percursos,
      eventos: eventos,
      estados: estados,
      grupos: grupos,
      mensagens: Mensagens.limpar_antigas(agora)
    }
  end

  @doc "Tamanho em disco das tabelas que crescem com o uso, em bytes."
  def tamanhos do
    %{rows: linhas} =
      Repo.query!("""
      SELECT relname, pg_total_relation_size(oid)
      FROM pg_class
      WHERE relname IN ('posicoes', 'percursos', 'eventos') AND relkind = 'r'
      """)

    Map.new(linhas, fn [tabela, bytes] -> {tabela, bytes} end)
  end

  @impl true
  def init(_opcoes) do
    # A primeira limpeza roda logo depois de subir, sem atrasar a inicialização.
    Process.send_after(self(), :limpar, :timer.minutes(1))
    {:ok, nil}
  end

  @impl true
  def handle_info(:limpar, estado) do
    Banco.preparar()
    removidas = executar()
    # Só contagens e tamanhos: nada de coordenada no log.
    Logger.info(
      "limpeza do histórico: #{inspect(removidas)}; tamanho em bytes: #{inspect(tamanhos())}"
    )

    Process.send_after(self(), :limpar, @intervalo)
    {:noreply, estado}
  end
end
