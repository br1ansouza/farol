defmodule Farol.Perfil do
  @moduledoc """
  Nome e foto de cada aparelho, visíveis só para quem está no mesmo grupo.
  """

  import Ecto.Query

  alias Farol.Acesso.{Aparelho, Limite, Nome}
  alias Farol.Perfil.{Foto, Imagem}
  alias Farol.Repo

  @envios_por_hora 10

  def renomear(%Aparelho{} = aparelho, nome) do
    case Nome.de_aparelho(nome) do
      {:ok, limpo} ->
        {1, _} =
          Repo.update_all(from(a in Aparelho, where: a.id == ^aparelho.id), set: [nome: limpo])

        {:ok, %{aparelho | nome: limpo}}

      :error ->
        {:error, :invalido}
    end
  end

  def trocar_foto(%Aparelho{} = aparelho, bytes) do
    with true <-
           Limite.permitir?({:foto, aparelho.id}, @envios_por_hora, 3600) ||
             {:error, :muitas_tentativas},
         {:ok, %{pequena: pequena, media: media, hash: hash}} <- Imagem.processar(bytes) do
      {:ok, _} =
        Repo.transaction(fn ->
          Repo.insert!(%Foto{aparelho_id: aparelho.id, pequena: pequena, media: media},
            on_conflict: {:replace, [:pequena, :media, :updated_at]},
            conflict_target: :aparelho_id
          )

          Repo.update_all(from(a in Aparelho, where: a.id == ^aparelho.id),
            set: [foto_hash: hash]
          )
        end)

      {:ok, hash}
    else
      {:error, :muitas_tentativas} = erro -> erro
      _ -> {:error, :invalido}
    end
  end

  def remover_foto(%Aparelho{} = aparelho) do
    {:ok, _} =
      Repo.transaction(fn ->
        Repo.delete_all(from f in Foto, where: f.aparelho_id == ^aparelho.id)
        Repo.update_all(from(a in Aparelho, where: a.id == ^aparelho.id), set: [foto_hash: nil])
      end)

    :ok
  end

  @doc "Foto de um aparelho do mesmo grupo de quem pede. Outro grupo responde como inexistente."
  def foto(%Aparelho{grupo_id: grupo_id}, alvo_id, tamanho) when tamanho in [:pequena, :media] do
    with {:ok, alvo_id} <- Ecto.UUID.cast(alvo_id),
         bytes when is_binary(bytes) <-
           Repo.one(
             from f in Foto,
               join: a in Aparelho,
               on: a.id == f.aparelho_id,
               where: a.id == ^alvo_id and a.grupo_id == ^grupo_id,
               select: field(f, ^tamanho)
           ) do
      {:ok, bytes}
    else
      _ -> {:error, :nao_encontrado}
    end
  end
end
