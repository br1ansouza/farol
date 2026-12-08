defmodule Farol.Localizacao.Estado do
  @moduledoc """
  Último estado conhecido de cada aparelho: onde está, se está parado ou em
  movimento, bateria e quando foi visto. Quem está com o app aberto recebe a
  mudança pelo canal do grupo.
  """

  import Ecto.Query

  alias Farol.Acesso.Aparelho
  alias Farol.Localizacao.{Avisos, Permanencia}
  alias Farol.Lugares
  alias Farol.Lugares.Lugar
  alias Farol.Repo

  @doc "Grava o estado se ele for mais novo que o que já existe e avisa o grupo."
  def atualizar(aparelho_id, posicao, agora \\ DateTime.utc_now()) do
    mudancas = [
      visto_em: posicao.registrada_em,
      ultima_lat: posicao.lat,
      ultima_lon: posicao.lon,
      ultima_precisao_m: posicao.precisao_m,
      ultima_velocidade_ms: posicao.velocidade_ms,
      ultimo_estado: posicao.estado,
      ultima_bateria: posicao.bateria
    ]

    anterior = Repo.get!(Aparelho, aparelho_id)
    grupo_id = anterior.grupo_id
    lugar = Lugares.em(grupo_id, posicao.lat, posicao.lon, posicao.precisao_m)
    lugar_id = lugar && lugar.id

    desde = estado_desde(anterior, posicao, lugar_id)
    {lugar_desde, avisada} = permanencia(anterior, posicao, lugar_id)

    # Lote atrasado (fila de quando estava sem rede) não sobrescreve estado mais novo.
    consulta =
      from a in Aparelho,
        where:
          a.id == ^aparelho_id and (is_nil(a.visto_em) or a.visto_em < ^posicao.registrada_em),
        select: a

    case Repo.update_all(consulta,
           # Posição nova significa que o aparelho voltou a compartilhar.
           set: [
             {:lugar_id, lugar_id},
             {:lugar_desde, lugar_desde},
             {:permanencia_avisada_dias, avisada},
             {:estado_desde, desde},
             {:pausado, false} | mudancas
           ]
         ) do
      {1, [aparelho]} ->
        estado = de(%{aparelho | lugar: lugar})

        FarolWeb.Endpoint.broadcast(
          "grupo:#{grupo_id}",
          "estado",
          Map.put(estado, :id, aparelho.id)
        )

        Permanencia.conferir(aparelho, lugar, posicao.registrada_em)
        Avisos.conferir(anterior, posicao, lugar, agora)

      _ ->
        :ok
    end
  end

  # "Em Casa há 2 h": o relógio só zera quando muda o estado ou o lugar.
  defp estado_desde(anterior, posicao, lugar_id) do
    if anterior.ultimo_estado == posicao.estado and anterior.lugar_id == lugar_id and
         anterior.estado_desde,
       do: anterior.estado_desde,
       else: posicao.registrada_em
  end

  # A permanência no lugar não zera quando a pessoa só anda dentro dele.
  defp permanencia(
         %{lugar_id: mesmo, lugar_desde: %DateTime{} = desde} = anterior,
         _posicao,
         mesmo
       )
       when not is_nil(mesmo),
       do: {desde, anterior.permanencia_avisada_dias}

  defp permanencia(_anterior, _posicao, nil), do: {nil, 0}
  defp permanencia(_anterior, posicao, _lugar_id), do: {posicao.registrada_em, 0}

  @doc "Marca o aparelho como pausado (ou de volta) e avisa o grupo."
  def pausar(%Aparelho{} = aparelho, pausado) when is_boolean(pausado) do
    {1, _} =
      Repo.update_all(from(a in Aparelho, where: a.id == ^aparelho.id), set: [pausado: pausado])

    FarolWeb.Endpoint.broadcast("grupo:#{aparelho.grupo_id}", "pausa", %{
      id: aparelho.id,
      pausado: pausado
    })

    :ok
  end

  @doc "O estado no formato entregue ao app. Nulo para quem ainda não enviou posição."
  def de(%Aparelho{visto_em: nil}), do: nil

  def de(%Aparelho{} = aparelho) do
    %{
      lat: aparelho.ultima_lat,
      lon: aparelho.ultima_lon,
      precisao_m: aparelho.ultima_precisao_m,
      velocidade_ms: aparelho.ultima_velocidade_ms,
      estado: aparelho.ultimo_estado,
      bateria: aparelho.ultima_bateria,
      visto_em: aparelho.visto_em,
      desde: aparelho.estado_desde || aparelho.visto_em,
      lugar: nome_do_lugar(aparelho.lugar)
    }
  end

  defp nome_do_lugar(%Lugar{nome: nome}), do: nome
  defp nome_do_lugar(_), do: nil
end
