defmodule Farol.Acesso do
  @moduledoc """
  Quem pode entrar e o que cada aparelho pode ver.

  Entra no grupo quem tem a chave do grupo. Depois disso a identidade é o
  aparelho: a chave do grupo não é mais usada no dia a dia.
  """

  import Ecto.Query

  alias Farol.Acesso.{Aparelho, Assinatura, Evento, Grupo, Limite, Nome}
  alias Farol.Banco
  alias Farol.Memoria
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

  # Trancar, destrancar e trocar a chave gravam um evento cada. Sem teto, um
  # aparelho enchia a tabela e tirava da lista o que os outros precisavam ver.
  @mudancas_no_grupo_por_minuto 10

  @tolerancia_do_relogio_s 120
  @janela_de_criacao_s 86_400

  def maximo_de_aparelhos, do: @maximo_de_aparelhos

  @doc """
  Cria um grupo e o primeiro aparelho. Qualquer aparelho com o app cria um
  grupo; o que segura o abuso é o limite por origem e o teto do servidor
  inteiro, por dia. Devolve a chave do grupo uma única vez.
  """
  def criar_grupo(nome_do_grupo, atributos_do_aparelho, ip) do
    with {:ok, nome_do_grupo} <- nome(nome_do_grupo),
         {:ok, nome, chave_publica} <- dados_do_aparelho(atributos_do_aparelho),
         :ok <- limitar_criacao(ip) do
      chave = nova_chave()

      Repo.transaction(fn ->
        criar_grupo_e_aparelho(nome_do_grupo, nome, chave_publica, chave)
      end)
    end
  end

  # Só pedido bem formado gasta a cota: erro de digitação não tranca ninguém.
  defp limitar_criacao(ip) do
    limites = Application.fetch_env!(:farol, :grupos_por_dia)

    if Limite.permitir?({:criar, origem(ip)}, limites[:por_origem], @janela_de_criacao_s) and
         Limite.permitir?(:criar_global, limites[:no_servidor], @janela_de_criacao_s),
       do: :ok,
       else: {:error, :muitas_tentativas}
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

  Assinatura que confere, mas chegou fora do prazo ou repetida, devolve o
  motivo: o aparelho continua no grupo. Relógio de celular atrasa e a rede
  repete requisição sozinha; quem chama não pode tratar isso como remoção.

  Com `memoria: true`, o aparelho que já foi identificado antes não é lido do
  banco de novo, e o que volta traz só id, grupo e chave pública. Serve para a
  rota que se repete o dia inteiro e não precisa de mais que isso.
  """
  def autenticar(aparelho_id, quando, assinatura, metodo, caminho, corpo, opcoes \\ []) do
    with {:ok, aparelho_id} <- Ecto.UUID.cast(aparelho_id),
         {segundos, ""} <- Integer.parse(quando),
         {:ok, assinatura_bruta} <- Base.decode64(assinatura),
         %Aparelho{} = aparelho <- buscar_aparelho(aparelho_id, opcoes[:memoria] == true),
         texto = Assinatura.texto_assinado(metodo, caminho, quando, corpo),
         true <- Assinatura.confere?(aparelho.chave_publica, texto, assinatura_bruta),
         {:ok, identificador} <- Assinatura.identificador(assinatura_bruta),
         :ok <- no_prazo(segundos),
         :ok <- inedita(aparelho.id, identificador) do
      {:ok, aparelho}
    else
      {:error, motivo} when motivo in [:fora_do_prazo, :repetida] -> {:error, motivo}
      _ -> :error
    end
  end

  defp buscar_aparelho(id, false), do: Repo.get(Aparelho, id)

  defp buscar_aparelho(id, true) do
    Memoria.aparelho(id) || guardar(ler_do_banco(id))
  end

  # A rota que usa a memória não passa pelo teste de conexões do roteador: ela
  # quase nunca consulta o banco. Quando consulta, ele pode ter dormido.
  defp ler_do_banco(id) do
    Banco.preparar()
    Repo.get(Aparelho, id)
  end

  defp guardar(nil), do: nil

  defp guardar(%Aparelho{} = aparelho) do
    Memoria.guardar_aparelho(aparelho)
    aparelho
  end

  defp no_prazo(segundos) do
    if abs(System.os_time(:second) - segundos) <= @tolerancia_do_relogio_s do
      :ok
    else
      {:error, :fora_do_prazo}
    end
  end

  defp inedita(aparelho_id, identificador) do
    if Limite.primeira_vez?({aparelho_id, identificador}, 2 * @tolerancia_do_relogio_s) do
      :ok
    else
      {:error, :repetida}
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

    with :ok <-
           atualizar_grupo(
             aparelho,
             [chave_hash: hash(chave), trancado: false, tranca_sozinho_em: prazo()],
             "chave_trocada"
           ) do
      {:ok, chave}
    end
  end

  @doc """
  Remove um aparelho do mesmo grupo (ou o próprio: sair). Alvo de outro grupo
  responde como inexistente. Quando sai o último aparelho, o grupo é apagado.
  """
  def remover_aparelho(%Aparelho{} = autor, alvo_id) do
    with {:ok, alvo_id} <- Ecto.UUID.cast(alvo_id),
         %Aparelho{} = alvo <- Repo.get_by(Aparelho, id: alvo_id, grupo_id: autor.grupo_id),
         {:ok, _} <- Repo.transaction(fn -> apagar_aparelho(autor, alvo) end) do
      Memoria.esquecer_aparelho(alvo.id)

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
      {:error, :fora_do_grupo} = erro -> erro
      _ -> {:error, :nao_encontrado}
    end
  end

  defp apagar_aparelho(autor, alvo) do
    # Trava a linha do grupo, como a entrada faz: sair e entrar ao mesmo tempo não se atropelam.
    travar_grupo(autor.grupo_id)
    # Com a trava na mão: quem foi removido enquanto pedia não remove ninguém, e
    # o alvo que outro já tirou não existe mais.
    if not membro?(autor), do: Repo.rollback(:fora_do_grupo)
    if not membro?(alvo), do: Repo.rollback(:nao_encontrado)
    Repo.delete!(alvo)

    if quantos_aparelhos(autor.grupo_id) == 0 do
      # Saiu o último: o grupo vai junto, com lugares e eventos. Coordenada de casa
      # e de trabalho não fica guardada sem ninguém no grupo para ver.
      Repo.delete_all(from g in Grupo, where: g.id == ^autor.grupo_id)
    else
      registrar_saida(autor, alvo)
    end
  end

  defp registrar_saida(autor, alvo) do
    tipo = if alvo.id == autor.id, do: "aparelho_saiu", else: "aparelho_removido"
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

  # A requisição foi autenticada antes: até aqui o aparelho pode ter sido removido.
  # Com a linha do grupo travada, quem não está mais nele não muda nada. Sem isso,
  # o removido que disparasse uma troca de chave na mesma hora desfazia a tranca.
  defp atualizar_grupo(%Aparelho{} = aparelho, mudancas, tipo) do
    if Limite.permitir?({:grupo, aparelho.id}, @mudancas_no_grupo_por_minuto, 60),
      do: gravar_no_grupo(aparelho, mudancas, tipo),
      else: {:error, :muitas_tentativas}
  end

  defp gravar_no_grupo(%Aparelho{} = aparelho, mudancas, tipo) do
    Repo.transaction(fn ->
      travar_grupo(aparelho.grupo_id)
      if not membro?(aparelho), do: Repo.rollback(:fora_do_grupo)

      Repo.update_all(from(g in Grupo, where: g.id == ^aparelho.grupo_id),
        set: [{:updated_at, DateTime.utc_now()} | mudancas]
      )

      Repo.insert!(evento(aparelho, tipo))
    end)
    |> case do
      {:ok, _} -> :ok
      {:error, :fora_do_grupo} = erro -> erro
    end
  end

  defp travar_grupo(grupo_id) do
    Repo.one(from g in Grupo, where: g.id == ^grupo_id, select: g.id, lock: "FOR UPDATE")
  end

  defp membro?(%Aparelho{id: id, grupo_id: grupo_id}),
    do: Repo.exists?(from a in Aparelho, where: a.id == ^id and a.grupo_id == ^grupo_id)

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
