defmodule Farol.Localizacao do
  @moduledoc """
  Recebe e guarda as posições enviadas pelos aparelhos.
  """

  alias Farol.Localizacao.{Estado, Posicao}
  alias Farol.Repo

  @tamanho_maximo_lote 500

  def tamanho_maximo_lote, do: @tamanho_maximo_lote

  @doc """
  Grava um lote de posições de um aparelho.

  Posição inválida é descartada sem derrubar o resto do lote: o aparelho apaga
  da fila o que foi respondido e não fica reenviando um ponto absurdo para sempre.
  Devolve quantas foram aceitas (incluindo as já recebidas antes) e quantas
  foram rejeitadas.
  """
  def registrar_lote(aparelho_id, posicoes, agora \\ DateTime.utc_now())

  def registrar_lote(_aparelho_id, posicoes, _agora) when length(posicoes) > @tamanho_maximo_lote,
    do: {:error, :lote_grande_demais}

  def registrar_lote(aparelho_id, posicoes, agora) when is_list(posicoes) do
    {validas, rejeitadas} =
      posicoes
      |> Enum.map(&validar(aparelho_id, &1, agora))
      |> Enum.split_with(&match?({:ok, _}, &1))

    recebida_em = DateTime.utc_now()

    linhas =
      validas
      |> Enum.map(fn {:ok, posicao} -> Map.put(posicao, :inserted_at, recebida_em) end)
      |> Enum.uniq_by(& &1.id)

    Repo.insert_all(Posicao, linhas, on_conflict: :nothing, conflict_target: :id)

    case Enum.max_by(linhas, & &1.registrada_em, DateTime, fn -> nil end) do
      nil -> :ok
      mais_recente -> Estado.atualizar(aparelho_id, mais_recente)
    end

    {:ok, %{aceitas: length(linhas), rejeitadas: length(rejeitadas)}}
  end

  defp validar(aparelho_id, atributos, agora) when is_map(atributos) do
    changeset = Posicao.changeset(aparelho_id, atributos, agora)

    if changeset.valid? do
      posicao = Ecto.Changeset.apply_changes(changeset)
      {:ok, Map.take(posicao, Posicao.__schema__(:fields) -- [:inserted_at])}
    else
      :rejeitada
    end
  end

  defp validar(_aparelho_id, _atributos, _agora), do: :rejeitada
end
