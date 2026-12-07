defmodule Farol.Acesso do
  @moduledoc """
  Quem pode entrar e o que cada aparelho pode ver.

  Entra no grupo quem tem a chave do grupo. Depois disso a identidade é o
  aparelho: a chave do grupo não é mais usada no dia a dia.
  """

  import Ecto.Query

  alias Farol.Acesso.{Aparelho, Assinatura, Evento, Grupo, Limite, Nome}
  alias Farol.Repo

  @maximo_de_aparelhos 12
  # A mensagem com a chave fica guardada no WhatsApp de todo mundo; depois deste
  # prazo o grupo para de aceitar aparelho novo até alguém destrancar.
  @prazo_aberto_s 24 * 60 * 60

  @tentativas_por_ip 10
  # Falhas somadas de todas as origens. Só conta chave bem formada que não abriu
  # nada: lixo enviado de muitos endereços não tranca a entrada de quem tem a chave.
  @falhas_globais 200
  @janela_s 15 * 60

  @tolerancia_do_relogio_s 120

  def maximo_de_aparelhos, do: @maximo_de_aparelhos

  @doc """
  Cria um grupo e o primeiro aparelho. Exige o segredo de instalação, para que
  ninguém na internet crie grupos neste servidor. Devolve a chave do grupo uma
  única vez.
  """
  def criar_grupo(segredo, nome_do_grupo, atributos_do_aparelho, ip) do
    with :ok <- limitar({:criar, origem(ip)}, @tentativas_por_ip),
         :ok <- sem_excesso_de_falhas(:criar_global),
         :ok <- conferir_segredo(segredo),
         {:ok, nome_do_grupo} <- nome(nome_do_grupo),
         {:ok, nome, chave_publica} <- dados_do_aparelho(atributos_do_aparelho) do
      chave = nova_chave()

      Repo.transaction(fn ->
        criar_grupo_e_aparelho(nome_do_grupo, nome, chave_publica, chave)
      end)
    end
  end

  defp criar_grupo_e_aparelho(nome_do_grupo, nome, chave_publica, chave) do
    grupo =
      Repo.insert!(%Grupo{
        nome: nome_do_grupo,
        chave_hash: hash(chave),
        tranca_sozinho_em: prazo()
      })

    # Chave pública já cadastrada em outro grupo: o insert é ignorado e nada é criado.
    aparelho =
      Repo.insert!(%Aparelho{grupo_id: grupo.id, nome: nome, chave_publica: chave_publica},
        on_conflict: :nothing,
        conflict_target: :chave_publica
      )

    if Repo.exists?(from a in Aparelho, where: a.id == ^aparelho.id) do
      Repo.insert!(evento(aparelho, "grupo_criado"))
      %{grupo: grupo, aparelho: aparelho, chave: chave}
    else
      Repo.rollback(:invalido)
    end
  end

  @doc """
  Entra no grupo com a chave. Chave errada, grupo trancado, grupo cheio e
  grupo inexistente respondem igual: quem tenta não descobre qual foi o caso.
  """
  def entrar(chave, atributos_do_aparelho, ip) do
    with :ok <- limitar({:entrar, origem(ip)}, @tentativas_por_ip),
         :ok <- sem_excesso_de_falhas(:entrar_global),
         {:ok, nome, chave_publica} <- dados_do_aparelho(atributos_do_aparelho),
         true <- bem_formada?(chave),
         {:ok, entrada} <- Repo.transaction(fn -> entrar_no_grupo(chave, nome, chave_publica) end) do
      {:ok, entrada}
    else
      {:error, :recusado} ->
        # Chave com cara de chave que não abriu grupo nenhum: tentativa de adivinhar.
        Limite.registrar(:entrar_global, @janela_s)
        {:error, :recusado}

      {:error, :muitas_tentativas} = erro ->
        erro

      _ ->
        {:error, :recusado}
    end
  end

  defp entrar_no_grupo(chave, nome, chave_publica) do
    # Trava a linha do grupo: duas entradas simultâneas não furam o limite de aparelhos.
    grupo = Repo.one(from g in Grupo, where: g.chave_hash == ^hash(chave), lock: "FOR UPDATE")

    with %Grupo{} <- grupo,
         true <- aceita_novos?(grupo),
         true <- quantos_aparelhos(grupo.id) < @maximo_de_aparelhos,
         {:ok, aparelho} <-
           Repo.insert(%Aparelho{grupo_id: grupo.id, nome: nome, chave_publica: chave_publica},
             on_conflict: :nothing,
             conflict_target: :chave_publica
           ),
         # Chave pública já cadastrada: o insert é ignorado e o id gerado não existe.
         true <- Repo.exists?(from a in Aparelho, where: a.id == ^aparelho.id) do
      Repo.insert!(evento(aparelho, "aparelho_entrou"))
      %{grupo: grupo, aparelho: aparelho}
    else
      _ -> Repo.rollback(:recusado)
    end
  end

  @doc """
  Identifica o aparelho pela assinatura da requisição. A assinatura vale por
  pouco tempo e uma vez só.
  """
  def autenticar(aparelho_id, quando, assinatura, metodo, caminho, corpo) do
    with {:ok, aparelho_id} <- Ecto.UUID.cast(aparelho_id),
         {segundos, ""} <- Integer.parse(quando),
         true <- abs(System.os_time(:second) - segundos) <= @tolerancia_do_relogio_s,
         {:ok, assinatura_bruta} <- Base.decode64(assinatura),
         %Aparelho{} = aparelho <- Repo.get(Aparelho, aparelho_id),
         texto = Assinatura.texto_assinado(metodo, caminho, quando, corpo),
         true <- Assinatura.confere?(aparelho.chave_publica, texto, assinatura_bruta),
         {:ok, identificador} <- Assinatura.identificador(assinatura_bruta),
         true <- Limite.primeira_vez?({aparelho.id, identificador}, 2 * @tolerancia_do_relogio_s) do
      {:ok, aparelho}
    else
      _ -> :error
    end
  end

  def grupo_de(%Aparelho{grupo_id: grupo_id}) do
    grupo = Repo.get!(Grupo, grupo_id)

    aparelhos =
      Repo.all(
        from a in Aparelho,
          where: a.grupo_id == ^grupo_id,
          order_by: a.inserted_at,
          preload: :lugar
      )

    %{grupo: grupo, aparelhos: aparelhos, aceita_novos: aceita_novos?(grupo)}
  end

  def trancar(%Aparelho{} = aparelho) do
    atualizar_grupo(aparelho, [trancado: true], "grupo_trancado")
  end

  def destrancar(%Aparelho{} = aparelho) do
    atualizar_grupo(aparelho, [trancado: false, tranca_sozinho_em: prazo()], "grupo_destrancado")
  end

  @doc "Troca a chave do grupo. A antiga para de valer na hora; quem já está dentro continua."
  def trocar_chave(%Aparelho{} = aparelho) do
    chave = nova_chave()

    atualizar_grupo(
      aparelho,
      [chave_hash: hash(chave), trancado: false, tranca_sozinho_em: prazo()],
      "chave_trocada"
    )

    {:ok, chave}
  end

  @doc """
  Remove um aparelho do mesmo grupo (ou o próprio: sair). Alvo de outro grupo
  responde como inexistente.
  """
  def remover_aparelho(%Aparelho{} = autor, alvo_id) do
    with {:ok, alvo_id} <- Ecto.UUID.cast(alvo_id),
         %Aparelho{} = alvo <- Repo.get_by(Aparelho, id: alvo_id, grupo_id: autor.grupo_id) do
      {:ok, _} = Repo.transaction(fn -> apagar_aparelho(autor, alvo) end)

      # Derruba na hora o socket do aparelho removido, se estiver aberto.
      Phoenix.PubSub.broadcast(Farol.PubSub, "aparelho:#{alvo.id}", %Phoenix.Socket.Broadcast{
        topic: "aparelho:#{alvo.id}",
        event: "disconnect",
        payload: %{}
      })

      Phoenix.PubSub.broadcast(Farol.PubSub, "grupo:#{alvo.grupo_id}", %Phoenix.Socket.Broadcast{
        topic: "grupo:#{alvo.grupo_id}",
        event: "aparelho_saiu",
        payload: %{id: alvo.id}
      })

      :ok
    else
      _ -> {:error, :nao_encontrado}
    end
  end

  defp apagar_aparelho(autor, alvo) do
    tipo = if alvo.id == autor.id, do: "aparelho_saiu", else: "aparelho_removido"
    Repo.delete!(alvo)
    Repo.insert!(evento(alvo, tipo))

    # Quem foi removido por outro ainda tem o convite guardado (ou pode ter gerado um
    # só dele antes de sair): a chave atual deixa de valer e o grupo fica trancado.
    if alvo.id != autor.id do
      Repo.update_all(from(g in Grupo, where: g.id == ^autor.grupo_id),
        set: [chave_hash: hash(nova_chave()), trancado: true, updated_at: DateTime.utc_now()]
      )
    end
  end

  def eventos(%Aparelho{grupo_id: grupo_id}, limite \\ 50) do
    Repo.all(
      from e in Evento,
        where: e.grupo_id == ^grupo_id,
        order_by: [desc: e.inserted_at],
        limit: ^limite
    )
  end

  defp atualizar_grupo(%Aparelho{} = aparelho, mudancas, tipo) do
    {:ok, _} =
      Repo.transaction(fn ->
        Repo.update_all(from(g in Grupo, where: g.id == ^aparelho.grupo_id),
          set: [{:updated_at, DateTime.utc_now()} | mudancas]
        )

        Repo.insert!(evento(aparelho, tipo))
      end)

    :ok
  end

  defp aceita_novos?(%Grupo{trancado: trancado, tranca_sozinho_em: ate}) do
    not trancado and DateTime.compare(DateTime.utc_now(), ate) == :lt
  end

  defp quantos_aparelhos(grupo_id) do
    Repo.aggregate(from(a in Aparelho, where: a.grupo_id == ^grupo_id), :count)
  end

  defp evento(%Aparelho{} = aparelho, tipo) do
    %Evento{
      grupo_id: aparelho.grupo_id,
      tipo: tipo,
      aparelho_id: aparelho.id,
      nome_do_aparelho: aparelho.nome
    }
  end

  defp dados_do_aparelho(%{"nome" => nome, "chave_publica" => chave_publica})
       when is_binary(chave_publica) do
    with {:ok, nome} <- nome(nome),
         {:ok, der} <- Base.decode64(chave_publica),
         true <- Assinatura.chave_valida?(der) do
      {:ok, nome, der}
    else
      _ -> {:error, :invalido}
    end
  end

  defp dados_do_aparelho(_), do: {:error, :invalido}

  defp nome(texto) do
    case Nome.limpar(texto) do
      {:ok, limpo} -> {:ok, limpo}
      :error -> {:error, :invalido}
    end
  end

  defp conferir_segredo(recebido) do
    esperado = Application.get_env(:farol, :segredo_de_instalacao)

    if is_binary(esperado) and byte_size(esperado) >= 32 and is_binary(recebido) and
         Plug.Crypto.secure_compare(recebido, esperado) do
      :ok
    else
      Limite.registrar(:criar_global, @janela_s)
      {:error, :recusado}
    end
  end

  defp sem_excesso_de_falhas(chave) do
    if Limite.bloqueado?(chave, @falhas_globais, @janela_s),
      do: {:error, :muitas_tentativas},
      else: :ok
  end

  # 256 bits em base64url sem preenchimento: sempre 43 caracteres.
  defp bem_formada?(chave), do: is_binary(chave) and chave =~ ~r/\A[A-Za-z0-9_-]{43}\z/

  # Um assinante IPv6 costuma ter um /64 inteiro: contar por endereço daria a ele
  # bilhões de tentativas. O limite vale para o prefixo.
  defp origem({a, b, c, d, _, _, _, _}), do: {a, b, c, d}
  defp origem(ip), do: ip

  defp limitar(chave, maximo) do
    if Limite.permitir?(chave, maximo, @janela_s), do: :ok, else: {:error, :muitas_tentativas}
  end

  # 256 bits do gerador criptográfico, em base64url: 43 caracteres.
  defp nova_chave, do: :crypto.strong_rand_bytes(32) |> Base.url_encode64(padding: false)

  # SHA-256 basta: a chave tem entropia alta, não é senha escolhida por gente.
  defp hash(chave), do: :crypto.hash(:sha256, chave)

  defp prazo, do: DateTime.add(DateTime.utc_now(), @prazo_aberto_s, :second)
end
