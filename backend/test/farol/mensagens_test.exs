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

    assert {:error, :nao_encontrado} = Mensagens.enviar(de, de_fora.id, "Oi 👋")
    assert {:error, :nao_encontrado} = Mensagens.enviar(de, de.id, "Oi 👋")
    assert {:error, :nao_encontrado} = Mensagens.enviar(de, Ecto.UUID.generate(), "Oi 👋")
    assert {:error, :invalido} = Mensagens.enviar(de, "nao-e-uuid", "Oi 👋")
    assert Mensagens.buscar_pendentes(de_fora) == []
  end

  test "só aceita os recados prontos do app: texto livre, vazio ou que não é texto é recusado", %{
    de: de,
    para: para
  } do
    assert {:error, :invalido} = Mensagens.enviar(de, para.id, "   ")
    assert {:error, :invalido} = Mensagens.enviar(de, para.id, "chegou em Casa")
    assert {:error, :invalido} = Mensagens.enviar(de, para.id, "Te amo")
    assert {:error, :invalido} = Mensagens.enviar(de, para.id, nil)
    assert {:ok, _} = Mensagens.enviar(de, para.id, "Cheguei 🏠")
    assert Mensagens.buscar_pendentes(para) |> Enum.map(& &1.texto) == ["Cheguei 🏠"]
  end

  test "limita a quantidade de recados por minuto", %{de: de, para: para} do
    for _ <- 1..12, do: {:ok, _} = Mensagens.enviar(de, para.id, "Oi 👋")

    assert {:error, :muitas_tentativas} = Mensagens.enviar(de, para.id, "Oi 👋")
  end

  test "recado entregue é apagado na limpeza; pendente recente fica", %{de: de, para: para} do
    {:ok, _} = Mensagens.enviar(de, para.id, "Tudo bem?")
    [_] = Mensagens.buscar_pendentes(para)
    {:ok, _} = Mensagens.enviar(de, para.id, "👍")

    assert Mensagens.limpar_antigas() == 1
    assert [%{texto: "👍"}] = Mensagens.buscar_pendentes(para)
  end

  test "recado que ninguém buscou em um dia vence", %{de: de, para: para} do
    {:ok, _} = Mensagens.enviar(de, para.id, "Tô indo")
    amanha = DateTime.add(DateTime.utc_now(), 25 * 3600, :second)

    assert Mensagens.limpar_antigas(amanha) == 1
    assert Mensagens.buscar_pendentes(para) == []
  end

  test "saber se há recado pendente acompanha o envio e a busca", %{de: de, para: para} do
    refute Mensagens.ha_pendentes?(para)

    {:ok, _} = Mensagens.enviar(de, para.id, "Oi 👋")
    assert Mensagens.ha_pendentes?(para)
    refute Mensagens.ha_pendentes?(de)

    [_] = Mensagens.buscar_pendentes(para)
    refute Mensagens.ha_pendentes?(para)
  end
end
