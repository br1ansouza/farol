defmodule Farol.AcessoFixtures do
  @moduledoc """
  Grupos e aparelhos de teste, com chave de verdade para assinar requisições.
  """

  import Plug.Conn

  alias Farol.Acesso
  alias Farol.Acesso.Assinatura

  @segredo "segredo-de-teste-com-pelo-menos-32-caracteres"

  def segredo, do: @segredo

  def nova_chave_de_aparelho do
    privada = :public_key.generate_key({:namedCurve, :secp256r1})
    {:ECPrivateKey, _, _, parametros, ponto, _} = privada

    {:SubjectPublicKeyInfo, der, _} =
      :public_key.pem_entry_encode(:SubjectPublicKeyInfo, {{:ECPoint, ponto}, parametros})

    {privada, Base.encode64(der)}
  end

  def ip, do: {127, 0, 0, System.unique_integer([:positive]) |> rem(250)}

  @doc "Cria um grupo e devolve o primeiro aparelho com a chave privada dele."
  def grupo_fixture(nome \\ "Família") do
    {privada, publica} = nova_chave_de_aparelho()

    {:ok, %{grupo: grupo, aparelho: aparelho, chave: chave}} =
      Acesso.criar_grupo(
        @segredo,
        nome,
        %{"nome" => "Primeiro", "chave_publica" => publica},
        ip()
      )

    %{grupo: grupo, aparelho: aparelho, chave: chave, privada: privada}
  end

  def entrar_fixture(chave, nome \\ "Segundo") do
    {privada, publica} = nova_chave_de_aparelho()

    {:ok, %{aparelho: aparelho}} =
      Acesso.entrar(chave, %{"nome" => nome, "chave_publica" => publica}, ip())

    %{aparelho: aparelho, privada: privada}
  end

  @doc "Faz a requisição assinada pelo aparelho, como o app faz."
  def requisitar(
        conn,
        %{aparelho: aparelho, privada: privada},
        metodo,
        caminho,
        corpo \\ nil,
        opcoes \\ []
      ) do
    texto = if corpo, do: Jason.encode!(corpo), else: ""
    quando = Keyword.get(opcoes, :quando, System.os_time(:second)) |> to_string()
    metodo_http = metodo |> to_string() |> String.upcase()

    assinatura =
      Assinatura.texto_assinado(metodo_http, caminho, quando, texto)
      |> :public_key.sign(:sha256, privada)
      |> Base.encode64()

    conn
    |> put_req_header("content-type", "application/json")
    |> put_req_header("x-farol-aparelho", Keyword.get(opcoes, :como, aparelho.id))
    |> put_req_header("x-farol-quando", quando)
    |> put_req_header("x-farol-assinatura", Keyword.get(opcoes, :assinatura, assinatura))
    |> Phoenix.ConnTest.dispatch(FarolWeb.Endpoint, metodo, caminho, texto)
  end
end
