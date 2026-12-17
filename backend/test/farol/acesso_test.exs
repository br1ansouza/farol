defmodule Farol.AcessoTest do
  use Farol.DataCase, async: false

  import Farol.AcessoFixtures

  alias Farol.Acesso
  alias Farol.Acesso.{Aparelho, Grupo, Limite, Nome}
  alias Farol.Lugares
  alias Farol.Lugares.Lugar

  setup do
    Limite.zerar()
    # A cota gasta aqui não pode sobrar para o módulo de teste que roda em seguida.
    on_exit(&Limite.zerar/0)
    :ok
  end

  defp aparelho_novo(nome \\ "Tablet") do
    {_privada, publica} = nova_chave_de_aparelho()
    %{"nome" => nome, "chave_publica" => publica}
  end

  describe "criar_grupo/3" do
    test "cria o grupo, o primeiro aparelho e devolve a chave uma vez" do
      assert {:ok, %{grupo: grupo, aparelho: aparelho, chave: chave}} =
               Acesso.criar_grupo("Família 🏠", aparelho_novo("Moto do Brian"), ip())

      assert grupo.nome == "Família 🏠"
      assert aparelho.nome == "Moto do Brian"
      assert String.length(chave) == 43
      # No banco fica só o hash.
      assert Repo.get!(Grupo, grupo.id).chave_hash == :crypto.hash(:sha256, chave)
      assert [%{tipo: "grupo_criado"}] = Acesso.eventos(aparelho)
    end

    test "cota por dia: por origem e no servidor inteiro" do
      padrao = Application.fetch_env!(:farol, :grupos_por_dia)
      on_exit(fn -> Application.put_env(:farol, :grupos_por_dia, padrao) end)
      Application.put_env(:farol, :grupos_por_dia, por_origem: 2, no_servidor: 3)

      casa = {10, 0, 0, 1}
      assert {:ok, _} = Acesso.criar_grupo("A", aparelho_novo(), casa)
      assert {:ok, _} = Acesso.criar_grupo("B", aparelho_novo(), casa)
      assert {:error, :muitas_tentativas} = Acesso.criar_grupo("C", aparelho_novo(), casa)

      # Pedido mal formado não gasta cota.
      assert {:error, :invalido} = Acesso.criar_grupo("", aparelho_novo(), {10, 0, 0, 2})

      # Outra origem ainda cria, até o teto do servidor.
      assert {:ok, _} = Acesso.criar_grupo("D", aparelho_novo(), {10, 0, 0, 2})

      assert {:error, :muitas_tentativas} =
               Acesso.criar_grupo("E", aparelho_novo(), {10, 0, 0, 3})

      assert Repo.aggregate(Grupo, :count) == 3
    end

    test "chave pública já usada em outro grupo é recusada sem criar o grupo" do
      {_privada, publica} = nova_chave_de_aparelho()
      repetido = %{"nome" => "X", "chave_publica" => publica}
      {:ok, _} = Acesso.criar_grupo("Primeiro", repetido, ip())

      assert {:error, :invalido} = Acesso.criar_grupo("Segundo", repetido, ip())
      assert Repo.aggregate(Grupo, :count) == 1
    end

    test "recusa chave pública que não é P-256" do
      invalido = %{"nome" => "X", "chave_publica" => Base.encode64(:crypto.strong_rand_bytes(91))}

      assert {:error, :invalido} = Acesso.criar_grupo("X", invalido, ip())
    end
  end

  describe "entrar/3" do
    # A chave tem 256 bits: errar não aproxima ninguém dela. Um bloqueio somado de
    # todas as origens só dava a um estranho o botão de fechar a entrada de todos.
    test "chaves erradas vindas de muitos endereços não fecham a entrada de quem tem a certa" do
      %{chave: chave} = grupo_fixture()
      errada = String.duplicate("A", 43)

      for a <- 1..30, _ <- 1..10 do
        assert {:error, :recusado} = Acesso.entrar(errada, aparelho_novo(), {172, 16, 9, a})
      end

      assert {:ok, _} = Acesso.entrar(chave, aparelho_novo(), {172, 16, 10, 1})
    end

    test "entra com a chave e todos ficam sabendo" do
      %{aparelho: primeiro, chave: chave} = grupo_fixture()

      assert {:ok, %{aparelho: novo}} = Acesso.entrar(chave, aparelho_novo("Tablet"), ip())

      assert novo.grupo_id == primeiro.grupo_id

      assert [%{tipo: "aparelho_entrou", nome_do_aparelho: "Tablet"} | _] =
               Acesso.eventos(primeiro)
    end

    test "chave errada, grupo trancado e chave antiga respondem igual" do
      %{aparelho: primeiro, chave: chave} = grupo_fixture()

      assert {:error, :recusado} = Acesso.entrar("chave-que-nao-existe", aparelho_novo(), ip())
      assert {:error, :recusado} = Acesso.entrar(nil, aparelho_novo(), ip())

      :ok = Acesso.trancar(primeiro)
      assert {:error, :recusado} = Acesso.entrar(chave, aparelho_novo(), ip())

      :ok = Acesso.destrancar(primeiro)
      assert {:ok, _} = Acesso.entrar(chave, aparelho_novo(), ip())

      {:ok, nova} = Acesso.trocar_chave(primeiro)
      assert {:error, :recusado} = Acesso.entrar(chave, aparelho_novo(), ip())
      assert {:ok, _} = Acesso.entrar(nova, aparelho_novo(), ip())
    end

    test "grupo tranca sozinho depois do prazo" do
      %{grupo: grupo, chave: chave} = grupo_fixture()
      ontem = DateTime.add(DateTime.utc_now(), -1, :second)
      Repo.update_all(from(g in Grupo, where: g.id == ^grupo.id), set: [tranca_sozinho_em: ontem])

      assert {:error, :recusado} = Acesso.entrar(chave, aparelho_novo(), ip())
    end

    test "respeita o limite de aparelhos por grupo" do
      %{chave: chave} = grupo_fixture()

      for _ <- 2..Acesso.maximo_de_aparelhos(),
          do: {:ok, _} = Acesso.entrar(chave, aparelho_novo(), ip())

      assert {:error, :recusado} = Acesso.entrar(chave, aparelho_novo(), ip())
    end

    test "a mesma chave pública não entra duas vezes" do
      %{chave: chave} = grupo_fixture()
      repetido = aparelho_novo()

      assert {:ok, _} = Acesso.entrar(chave, repetido, ip())
      assert {:error, :recusado} = Acesso.entrar(chave, repetido, ip())
    end

    test "lixo vindo de muitos endereços não tranca a entrada de quem tem a chave" do
      %{chave: chave} = grupo_fixture()

      for n <- 1..250,
          do: Acesso.entrar("errada", aparelho_novo(), {10, 0, div(n, 250), rem(n, 250)})

      assert {:ok, _} = Acesso.entrar(chave, aparelho_novo(), ip())
    end

    test "endereços do mesmo prefixo ipv6 contam juntos" do
      %{chave: chave} = grupo_fixture()

      for n <- 1..10,
          do: Acesso.entrar("errada", aparelho_novo(), {0x2001, 0xDB8, 1, 2, 0, 0, 0, n})

      assert {:error, :muitas_tentativas} =
               Acesso.entrar(chave, aparelho_novo(), {0x2001, 0xDB8, 1, 2, 9, 9, 9, 9})
    end

    test "limita força bruta por ip" do
      %{chave: chave} = grupo_fixture()
      origem = ip()
      for _ <- 1..10, do: Acesso.entrar("errada", aparelho_novo(), origem)

      assert {:error, :muitas_tentativas} = Acesso.entrar(chave, aparelho_novo(), origem)
    end
  end

  describe "mudanças no grupo" do
    test "trancar e destrancar sem parar é recusado, só para aquele aparelho" do
      %{aparelho: primeiro, chave: chave} = grupo_fixture()
      %{aparelho: segundo} = entrar_fixture(chave)

      for _ <- 1..5 do
        assert :ok = Acesso.trancar(primeiro)
        assert :ok = Acesso.destrancar(primeiro)
      end

      assert {:error, :muitas_tentativas} = Acesso.trancar(primeiro)
      assert {:error, :muitas_tentativas} = Acesso.trocar_chave(primeiro)
      assert :ok = Acesso.trancar(segundo)
    end
  end

  describe "remover_aparelho/2" do
    test "remove do próprio grupo e apaga o aparelho" do
      %{aparelho: primeiro, chave: chave} = grupo_fixture()
      %{aparelho: segundo} = entrar_fixture(chave)

      assert :ok = Acesso.remover_aparelho(primeiro, segundo.id)
      refute Repo.get(Aparelho, segundo.id)

      assert [%{tipo: "aparelho_removido", nome_do_aparelho: "Segundo"} | _] =
               Acesso.eventos(primeiro)
    end

    # A requisição do removido já tinha passado pela autenticação quando a
    # remoção aconteceu: o servidor ainda tem o aparelho dele na mão.
    test "quem foi removido no meio do pedido não troca a chave nem destranca o grupo" do
      %{aparelho: primeiro, chave: chave} = grupo_fixture()
      %{aparelho: segundo} = entrar_fixture(chave)
      :ok = Acesso.remover_aparelho(primeiro, segundo.id)

      assert {:error, :fora_do_grupo} = Acesso.trocar_chave(segundo)
      assert {:error, :fora_do_grupo} = Acesso.destrancar(segundo)
      assert {:error, :fora_do_grupo} = Acesso.trancar(segundo)

      assert %{grupo: %{trancado: true}} = Acesso.grupo_de(primeiro)
      refute Enum.any?(Acesso.eventos(primeiro), &(&1.tipo == "chave_trocada"))
    end

    test "quem foi removido no meio do pedido não remove ninguém" do
      %{aparelho: primeiro, chave: chave} = grupo_fixture()
      %{aparelho: segundo} = entrar_fixture(chave)
      %{aparelho: terceiro} = entrar_fixture(chave)
      :ok = Acesso.remover_aparelho(primeiro, segundo.id)

      assert {:error, :fora_do_grupo} = Acesso.remover_aparelho(segundo, terceiro.id)
      assert %{aparelhos: [_, _]} = Acesso.grupo_de(primeiro)
    end

    test "remover outro aparelho invalida a chave e tranca o grupo" do
      %{aparelho: primeiro, chave: chave} = grupo_fixture()
      %{aparelho: segundo} = entrar_fixture(chave)

      # Antes de ser removido, o segundo gera um convite que só ele conhece.
      {:ok, chave_do_segundo} = Acesso.trocar_chave(segundo)
      :ok = Acesso.remover_aparelho(primeiro, segundo.id)

      assert {:error, :recusado} = Acesso.entrar(chave, aparelho_novo(), ip())
      assert {:error, :recusado} = Acesso.entrar(chave_do_segundo, aparelho_novo(), ip())
      refute Acesso.grupo_de(primeiro).aceita_novos
    end

    test "sair por conta própria não mexe na chave do grupo" do
      %{chave: chave} = grupo_fixture()
      %{aparelho: segundo} = entrar_fixture(chave)

      :ok = Acesso.remover_aparelho(segundo, segundo.id)

      assert {:ok, _} = Acesso.entrar(chave, aparelho_novo(), ip())
    end

    test "quando sai o último aparelho, o grupo e os lugares dele são apagados" do
      %{grupo: grupo, aparelho: primeiro, chave: chave} = grupo_fixture()
      %{aparelho: segundo} = entrar_fixture(chave)
      casa = %{"nome" => "Casa", "lat" => -30.5, "lon" => -20.25, "raio_m" => 20}
      {:ok, _} = Lugares.criar(primeiro, casa)

      # Ainda tem gente: o grupo e o lugar ficam.
      :ok = Acesso.remover_aparelho(segundo, segundo.id)
      assert Repo.get(Grupo, grupo.id)
      assert Repo.get_by(Lugar, grupo_id: grupo.id)

      :ok = Acesso.remover_aparelho(primeiro, primeiro.id)
      refute Repo.get(Grupo, grupo.id)
      refute Repo.get_by(Lugar, grupo_id: grupo.id)

      # O convite antigo não abre mais nada.
      assert {:error, :recusado} = Acesso.entrar(chave, aparelho_novo(), ip())
    end

    test "aparelho de outro grupo responde como inexistente" do
      %{aparelho: de_a} = grupo_fixture("A")
      %{aparelho: de_b} = grupo_fixture("B")

      assert {:error, :nao_encontrado} = Acesso.remover_aparelho(de_a, de_b.id)
      assert {:error, :nao_encontrado} = Acesso.remover_aparelho(de_a, Ecto.UUID.generate())
      assert Repo.get(Aparelho, de_b.id)
    end
  end

  test "um grupo não vê aparelhos nem eventos do outro" do
    %{aparelho: de_a} = grupo_fixture("A")
    %{aparelho: de_b, chave: chave_b} = grupo_fixture("B")
    entrar_fixture(chave_b, "Visita")

    assert [%{id: id}] = Acesso.grupo_de(de_a).aparelhos
    assert id == de_a.id
    assert Enum.map(Acesso.eventos(de_a), & &1.tipo) == ["grupo_criado"]
    assert length(Acesso.grupo_de(de_b).aparelhos) == 2
  end

  describe "Nome.limpar/1" do
    test "aceita emoji e conta grafemas" do
      assert {:ok, "Brian 👨‍👩‍👧 / tablet"} = Nome.limpar("  Brian 👨‍👩‍👧 /  tablet ")
      assert {:ok, _} = Nome.limpar(String.duplicate("😀", 40))
      # Quarenta emojis compostos passam de 700 bytes: cabem em grafemas, não no teto de bytes.
      assert :error = Nome.limpar(String.duplicate("👨‍👩‍👧", 40))
      assert :error = Nome.limpar(String.duplicate("a", 41))
    end

    test "recusa nome com poucas letras e muitas marcas empilhadas" do
      empilhado = String.duplicate("a" <> String.duplicate("\u0301", 50), 40)
      assert String.length(empilhado) == 40

      assert :error = Nome.limpar(empilhado)
      assert :error = Nome.limpar(String.duplicate("a", 5_000))
    end

    test "remove controle e direção de texto, recusa vazio" do
      assert {:ok, "abc"} = Nome.limpar("a\u202Eb\u0000c\n")
      assert :error = Nome.limpar("\u200B\u202E")
      assert :error = Nome.limpar(<<255, 254>>)
      assert :error = Nome.limpar(nil)
    end
  end
end
