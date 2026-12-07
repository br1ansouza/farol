defmodule Farol.Perfil.Imagem do
  @moduledoc """
  Recebe a foto enviada por um aparelho e devolve duas versões novas, pequenas
  e sem metadado nenhum. O arquivo original é descartado: foto de celular
  costuma carregar no EXIF a coordenada de onde foi tirada.
  """

  alias Vix.Vips.{Image, Operation}

  @tamanho_maximo 200_000
  @lado_maximo 4_096
  @carregadores ~w(jpegload_buffer pngload_buffer webpload_buffer)
  @lado_pequena 96
  @lado_media 320

  @spec processar(binary()) ::
          {:ok, %{pequena: binary(), media: binary(), hash: String.t()}} | :error
  def processar(bytes) when is_binary(bytes) and byte_size(bytes) <= @tamanho_maximo do
    with {:ok, imagem} <- Image.new_from_buffer(bytes),
         # O tipo vem do conteúdo, não do que o cliente declarou.
         {:ok, carregador} when carregador in @carregadores <-
           Image.header_value(imagem, "vips-loader"),
         # Dimensão lida do cabeçalho, antes de descompactar qualquer coisa.
         true <- Image.width(imagem) <= @lado_maximo and Image.height(imagem) <= @lado_maximo,
         {:ok, media} <- recodificar(bytes, @lado_media),
         {:ok, pequena} <- recodificar(bytes, @lado_pequena) do
      hash =
        :crypto.hash(:sha256, media) |> Base.url_encode64(padding: false) |> binary_part(0, 22)

      {:ok, %{pequena: pequena, media: media, hash: hash}}
    else
      _ -> :error
    end
  end

  def processar(_), do: :error

  defp recodificar(bytes, lado) do
    with {:ok, miniatura} <-
           Operation.thumbnail_buffer(bytes, lado, height: lado, crop: :VIPS_INTERESTING_CENTRE) do
      Image.write_to_buffer(miniatura, ".webp[Q=80,keep=none]")
    end
  end
end
