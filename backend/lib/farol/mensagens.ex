defmodule Farol.Mensagens do
  @moduledoc """
  Recado curto de um aparelho para outro do mesmo grupo: "oi", "te amo", um
  emoji. Não é conversa: a mensagem fica guardada só até o destinatário buscar.
  """

  import Ecto.Query

  alias Farol.Acesso.{Aparelho, Limite}
  alias Farol.Banco
  alias Farol.Memoria
  alias Farol.Mensagens.Mensagem
  alias Farol.Repo

  # Recado é só pronto, sem texto livre: o Farol não é um app de conversa. A
  # lista é a mesma do app (`CompositorDeRecado.tsx`). Conferida aqui, quem chama
  # a API por fora não escreve o que quiser na notificação dos outros. Recado
  # novo entra primeiro nesta lista, depois no app.
  @prontos [
    "Oi 👋",
    "Te amo ❤️",
    "🤨",
    "Cheguei 🏠",
    "Tô indo",
    "Me liga 📞",
    "Tudo bem?",
    "😂",
    "Cuidado ⚠️",
    "👍"
  ]
  @envios_por_minuto 12
  # Destinatário que nunca busca não acumula recado para sempre.
  @validade_s 24 * 60 * 60

  @doc "Envia um recado para um aparelho do mesmo grupo. Destino de outro grupo responde como inexistente."
  def enviar(%Aparelho{} = de, para_id, texto) do
    with {:ok, para_id} <- Ecto.UUID.cast(para_id),
         true <- para_id != de.id,
         %Aparelho{} = para <- Repo.get_by(Aparelho, id: para_id, grupo_id: de.grupo_id),
         {:ok, texto} <- limpar(texto),
         true <-
           Limite.permitir?({:mensagem, de.id}, @envios_por_minuto, 60) ||
             {:error, :muitas_tentativas} do
      mensagem =
        Repo.insert!(%Mensagem{
          grupo_id: de.grupo_id,
          de_id: de.id,
          para_id: para.id,
          texto: texto
        })

      avisar(para.id)
      {:ok, mensagem}
    else
      {:error, :muitas_tentativas} = erro -> erro
      :error -> {:error, :invalido}
      {:error, :invalido} -> {:error, :invalido}
      _ -> {:error, :nao_encontrado}
    end
  end

  @doc """
  Avisa o aparelho de que há recado para ele. Só o aviso: o conteúdo o
  destinatário busca assinando a requisição.
  """
  def avisar(para_id) do
    Memoria.marcar_recado(para_id)
    FarolWeb.Endpoint.broadcast("caixa:#{para_id}", "mensagem", %{})
  end

  @doc """
  Aviso gerado pelo servidor sobre um aparelho ("chegou em Casa"), entregue pelo
  caminho dos recados aos outros aparelhos do grupo. Com
  `incluir_o_proprio: true`, vai para ele também.
  """
  def avisar_grupo(%Aparelho{} = sobre, texto, opcoes \\ []) do
    do_grupo = Repo.all(from a in Aparelho, where: a.grupo_id == ^sobre.grupo_id, select: a.id)
    destinos = if opcoes[:incluir_o_proprio], do: do_grupo, else: List.delete(do_grupo, sobre.id)
    agora = DateTime.utc_now()

    Repo.insert_all(
      Mensagem,
      Enum.map(destinos, fn para_id ->
        %{
          id: Ecto.UUID.generate(),
          grupo_id: sobre.grupo_id,
          de_id: sobre.id,
          para_id: para_id,
          texto: texto,
          automatica: true,
          inserted_at: agora
        }
      end)
    )

    Enum.each(destinos, &avisar/1)
  end

  @doc """
  Entrega ao aparelho os recados que ainda não buscou e marca como entregues:
  cada recado aparece uma vez só, no app aberto ou na notificação.
  """
  def buscar_pendentes(%Aparelho{id: id}) do
    limite = DateTime.add(DateTime.utc_now(), -@validade_s, :second)

    # Esquece antes de buscar e só guarda "nada pendente" depois: recado que chegar
    # no meio da busca marca de novo, e uma falha aqui não deixa resposta errada.
    Memoria.esquecer_recado(id)

    {_, entregues} =
      Repo.update_all(
        from(m in Mensagem,
          where: m.para_id == ^id and is_nil(m.entregue_em) and m.inserted_at > ^limite,
          select: m
        ),
        set: [entregue_em: DateTime.utc_now()]
      )

    Memoria.lembrar_recado(id, false)

    nomes =
      Repo.all(
        from a in Aparelho,
          where: a.id in ^Enum.map(entregues, & &1.de_id),
          select: {a.id, a.nome}
      )
      |> Map.new()

    entregues
    |> Enum.sort_by(& &1.inserted_at, DateTime)
    |> Enum.map(
      &%{
        id: &1.id,
        de_id: &1.de_id,
        de: Map.get(nomes, &1.de_id),
        texto: &1.texto,
        automatica: &1.automatica,
        em: &1.inserted_at
      }
    )
  end

  @doc """
  Diz se há recado esperando o aparelho, sem marcar nada como entregue.

  O fluxo de recados pergunta isso a cada reabertura. A resposta fica em
  memória; o banco só é consultado quando ela ainda não existe, como logo
  depois de o servidor subir.
  """
  def ha_pendentes?(%Aparelho{id: id}) do
    case Memoria.recado_pendente(id) do
      nil ->
        pendente = ha_pendentes_no_banco?(id)
        Memoria.lembrar_recado(id, pendente)
        # Recado que chegou durante a consulta já está marcado.
        pendente or Memoria.recado_pendente(id) == true

      pendente ->
        pendente
    end
  end

  defp ha_pendentes_no_banco?(id) do
    limite = DateTime.add(DateTime.utc_now(), -@validade_s, :second)

    # Quem pergunta é o fluxo de recados, que não passa pelo teste de conexões do roteador.
    Banco.preparar()

    Repo.exists?(
      from m in Mensagem,
        where: m.para_id == ^id and is_nil(m.entregue_em) and m.inserted_at > ^limite
    )
  end

  @doc "Apaga recados já entregues e os que venceram sem ser buscados."
  def limpar_antigas(agora \\ DateTime.utc_now()) do
    limite = DateTime.add(agora, -@validade_s, :second)

    {quantas, _} =
      Repo.delete_all(
        from m in Mensagem, where: not is_nil(m.entregue_em) or m.inserted_at < ^limite
      )

    quantas
  end

  defp limpar(texto) when is_binary(texto) and byte_size(texto) <= 100 do
    limpo =
      if String.valid?(texto), do: texto |> String.normalize(:nfc) |> String.trim(), else: ""

    if limpo in @prontos, do: {:ok, limpo}, else: {:error, :invalido}
  end

  defp limpar(_), do: {:error, :invalido}
end
