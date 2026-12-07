defmodule Farol.Lugares do
  @moduledoc """
  Lugares do grupo (casa, trabalho): um ponto e um raio. O estado de cada
  aparelho diz em que lugar ele está.
  """

  import Ecto.Query

  alias Farol.Acesso.{Aparelho, Nome}
  alias Farol.Lugares.Lugar
  alias Farol.Repo

  @maximo_por_grupo 30
  @raio_minimo_m 50
  @raio_maximo_m 2_000

  def listar(%Aparelho{grupo_id: grupo_id}) do
    Repo.all(from l in Lugar, where: l.grupo_id == ^grupo_id, order_by: l.nome)
  end

  def criar(%Aparelho{grupo_id: grupo_id}, atributos) do
    with {:ok, campos} <- validar(atributos),
         true <-
           Repo.aggregate(from(l in Lugar, where: l.grupo_id == ^grupo_id), :count) <
             @maximo_por_grupo do
      lugar = Repo.insert!(struct(Lugar, Map.put(campos, :grupo_id, grupo_id)))
      recalcular(grupo_id)
      {:ok, lugar}
    else
      _ -> {:error, :invalido}
    end
  end

  def atualizar(%Aparelho{} = aparelho, id, atributos) do
    with {:ok, lugar} <- buscar(aparelho, id),
         {:ok, campos} <- validar(atributos) do
      lugar = lugar |> Ecto.Changeset.change(campos) |> Repo.update!()
      recalcular(aparelho.grupo_id)
      {:ok, lugar}
    end
  end

  def remover(%Aparelho{} = aparelho, id) do
    with {:ok, lugar} <- buscar(aparelho, id) do
      Repo.delete!(lugar)
      :ok
    end
  end

  @doc """
  Lugar do grupo que contém o ponto. Com mais de um, vence o de menor raio: o
  mais específico.
  """
  def em(grupo_id, lat, lon) do
    Repo.one(
      from l in Lugar,
        where: l.grupo_id == ^grupo_id,
        where:
          fragment(
            "ST_DWithin(?, ST_SetSRID(ST_MakePoint(?, ?), 4326)::geography, ?)",
            field(l, :ponto),
            ^lon,
            ^lat,
            l.raio_m
          ),
        order_by: l.raio_m,
        limit: 1
    )
  end

  # Lugar de outro grupo responde como inexistente.
  defp buscar(%Aparelho{grupo_id: grupo_id}, id) do
    with {:ok, id} <- Ecto.UUID.cast(id),
         %Lugar{} = lugar <- Repo.get_by(Lugar, id: id, grupo_id: grupo_id) do
      {:ok, lugar}
    else
      _ -> {:error, :nao_encontrado}
    end
  end

  # Mudou um lugar: quem já estava dentro (ou fora) dele passa a refletir isso
  # sem esperar a próxima posição.
  defp recalcular(grupo_id) do
    Repo.query!(
      """
      UPDATE aparelhos a SET lugar_id = (
        SELECT l.id FROM lugares l
        WHERE l.grupo_id = a.grupo_id
          AND ST_DWithin(l.ponto, ST_SetSRID(ST_MakePoint(a.ultima_lon, a.ultima_lat), 4326)::geography, l.raio_m)
        ORDER BY l.raio_m LIMIT 1
      )
      WHERE a.grupo_id = $1 AND a.ultima_lat IS NOT NULL
      """,
      [Ecto.UUID.dump!(grupo_id)]
    )
  end

  defp validar(%{"nome" => nome, "lat" => lat, "lon" => lon, "raio_m" => raio})
       when is_number(lat) and is_number(lon) and is_integer(raio) do
    with {:ok, nome} <- Nome.limpar(nome),
         true <- lat >= -90 and lat <= 90 and lon >= -180 and lon <= 180,
         true <- raio >= @raio_minimo_m and raio <= @raio_maximo_m do
      {:ok, %{nome: nome, lat: lat / 1, lon: lon / 1, raio_m: raio}}
    else
      _ -> {:error, :invalido}
    end
  end

  defp validar(_), do: {:error, :invalido}
end
