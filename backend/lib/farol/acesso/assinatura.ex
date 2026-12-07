defmodule Farol.Acesso.Assinatura do
  @moduledoc """
  A credencial de um aparelho é a chave privada dele, que nunca sai do Android
  Keystore. Cada requisição vem assinada; o servidor confere com a chave
  pública cadastrada na entrada.
  """

  @secp256r1 {1, 2, 840, 10_045, 3, 1, 7}
  # Chave pública P-256 em SubjectPublicKeyInfo tem sempre 91 bytes.
  @tamanho_da_chave 91

  @spec chave_valida?(term()) :: boolean()
  def chave_valida?(der), do: match?({:ok, _}, decodificar(der))

  @spec texto_assinado(String.t(), String.t(), String.t(), binary()) :: String.t()
  def texto_assinado(metodo, caminho, quando, corpo) do
    hash = :crypto.hash(:sha256, corpo) |> Base.encode16(case: :lower)
    Enum.join([metodo, caminho, quando, hash], "\n")
  end

  @spec confere?(binary(), String.t(), binary()) :: boolean()
  def confere?(chave_publica, texto, assinatura) do
    case decodificar(chave_publica) do
      {:ok, chave} -> verificar(texto, assinatura, chave)
      :error -> false
    end
  end

  defp verificar(texto, assinatura, chave) do
    :public_key.verify(texto, :sha256, assinatura, chave)
  rescue
    # Assinatura que não é DER válido levanta erro em vez de devolver false.
    _ -> false
  end

  defp decodificar(der) when is_binary(der) and byte_size(der) == @tamanho_da_chave do
    case :public_key.pem_entry_decode({:SubjectPublicKeyInfo, der, :not_encrypted}) do
      {{:ECPoint, _}, {:namedCurve, @secp256r1}} = chave -> {:ok, chave}
      _ -> :error
    end
  rescue
    _ -> :error
  end

  defp decodificar(_), do: :error
end
