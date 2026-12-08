defmodule Farol.MensagensTest do
  use Farol.DataCase, async: false

  import Farol.AcessoFixtures

  alias Farol.Acesso.Limite
  alias Farol.Mensagens

  setup do
    Limite.zerar()
    %{aparelho: de, chave: chave} = grupo_fixture()
    %{aparelho: para} = entrar_fixture(chave, "Moto")
    %{de: de, para: para, chave: chave}
  end

  test "o recado chega uma vez só, com o nome de quem mandou", %{de: de, para: para} do
    assert {:ok, _} = Mensagens.enviar(de, para.id, " Te amo ❤️ ")

    assert [%{texto: "Te amo ❤️", de: "Primeiro", de_id: de_id}] = Mensagens.buscar_pendentes(para)
    assert de_id == de.id
    assert Mensagens.buscar_pendentes(para) == []
    assert Mensagens.buscar_pendentes(de) == []
  end

  test "só o destinatário recebe, mesmo dentro do grupo", %{de: de, para: para, chave: chave} do
    %{aparelho: terceiro} = entrar_fixture(chave, "Tablet")
    {:ok, _} = Mensagens.enviar(de, para.id, "🤨")

    assert Mensagens.buscar_pendentes(terceiro) == []
    assert [%{texto: "🤨"}] = Mensagens.buscar_pendentes(para)
  end

  test "não envia para outro grupo, para si mesmo nem para quem não existe", %{de: de} do
    %{aparelho: de_fora} = grupo_fixture("Outro")

    assert {:error, :nao_encontrado} = Mensagens.enviar(de, de_fora.id, "oi")
    assert {:error, :nao_encontrado} = Mensagens.enviar(de, de.id, "oi")
    assert {:error, :nao_encontrado} = Mensagens.enviar(de, Ecto.UUID.generate(), "oi")
    assert {:error, :invalido} = Mensagens.enviar(de, "nao-e-uuid", "oi")
    assert Mensagens.buscar_pendentes(de_fora) == []
  end

  test "recusa texto vazio, comprido demais ou que não é texto", %{de: de, para: para} do
    assert {:error, :invalido} = Mensagens.enviar(de, para.id, "   ")
    assert {:error, :invalido} = Mensagens.enviar(de, para.id, String.duplicate("a", 61))
    assert {:error, :invalido} = Mensagens.enviar(de, para.id, nil)
    assert {:ok, _} = Mensagens.enviar(de, para.id, String.duplicate("a", 60))
  end

  test "limita a quantidade de recados por minuto", %{de: de, para: para} do
    for _ <- 1..12, do: {:ok, _} = Mensagens.enviar(de, para.id, "oi")

    assert {:error, :muitas_tentativas} = Mensagens.enviar(de, para.id, "oi")
  end

  test "recado entregue é apagado na limpeza; pendente recente fica", %{de: de, para: para} do
    {:ok, _} = Mensagens.enviar(de, para.id, "primeiro")
    [_] = Mensagens.buscar_pendentes(para)
    {:ok, _} = Mensagens.enviar(de, para.id, "segundo")

    assert Mensagens.limpar_antigas() == 1
    assert [%{texto: "segundo"}] = Mensagens.buscar_pendentes(para)
  end

  test "recado que ninguém buscou em um dia vence", %{de: de, para: para} do
    {:ok, _} = Mensagens.enviar(de, para.id, "velho")
    amanha = DateTime.add(DateTime.utc_now(), 25 * 3600, :second)

    assert Mensagens.limpar_antigas(amanha) == 1
    assert Mensagens.buscar_pendentes(para) == []
  end

  test "saber se há recado pendente acompanha o envio e a busca", %{de: de, para: para} do
    refute Mensagens.ha_pendentes?(para)

    {:ok, _} = Mensagens.enviar(de, para.id, "oi")
    assert Mensagens.ha_pendentes?(para)
    refute Mensagens.ha_pendentes?(de)

    [_] = Mensagens.buscar_pendentes(para)
    refute Mensagens.ha_pendentes?(para)
  end
end
