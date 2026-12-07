defmodule FarolWeb.PerfilController do
  use FarolWeb, :controller

  alias Farol.Localizacao.Estado
  alias Farol.Perfil

  action_fallback FarolWeb.FallbackController

  def renomear(conn, %{"nome" => nome}) do
    with {:ok, aparelho} <- Perfil.renomear(conn.assigns.aparelho, nome) do
      json(conn, %{nome: aparelho.nome})
    end
  end

  def renomear(_conn, _params), do: {:error, :invalido}

  def compartilhamento(conn, %{"ativo" => ativo}) when is_boolean(ativo) do
    :ok = Estado.pausar(conn.assigns.aparelho, not ativo)
    json(conn, %{pausado: not ativo})
  end

  def compartilhamento(_conn, _params), do: {:error, :invalido}

  def trocar_foto(conn, %{"foto" => base64}) when is_binary(base64) do
    with {:ok, bytes} <- decodificar(base64),
         {:ok, hash} <- Perfil.trocar_foto(conn.assigns.aparelho, bytes) do
      json(conn, %{foto_hash: hash})
    end
  end

  def trocar_foto(_conn, _params), do: {:error, :invalido}

  def remover_foto(conn, _params) do
    :ok = Perfil.remover_foto(conn.assigns.aparelho)
    send_resp(conn, :no_content, "")
  end

  def foto(conn, %{"id" => id, "tamanho" => tamanho}) when tamanho in ~w(pequena media) do
    with {:ok, bytes} <- Perfil.foto(conn.assigns.aparelho, id, String.to_existing_atom(tamanho)) do
      conn
      # Tipo fixo: o que sai daqui foi recodificado pelo servidor e é sempre WebP.
      |> put_resp_content_type("image/webp", nil)
      |> put_resp_header("x-content-type-options", "nosniff")
      |> put_resp_header("cache-control", "private, no-store")
      |> send_resp(200, bytes)
    end
  end

  def foto(_conn, _params), do: {:error, :nao_encontrado}

  defp decodificar(base64) do
    case Base.decode64(base64) do
      {:ok, bytes} -> {:ok, bytes}
      :error -> {:error, :invalido}
    end
  end
end
