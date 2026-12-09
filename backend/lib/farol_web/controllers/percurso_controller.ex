defmodule FarolWeb.PercursoController do
  use FarolWeb, :controller

  alias Farol.Percursos

  action_fallback FarolWeb.FallbackController

  def index(conn, _params) do
    percursos =
      for {percurso, nome} <- Percursos.listar(conn.assigns.aparelho) do
        %{
          id: percurso.id,
          aparelho_id: percurso.aparelho_id,
          aparelho: nome,
          inicio_em: percurso.inicio_em,
          fim_em: percurso.fim_em,
          origem: percurso.origem,
          destino: percurso.destino,
          duracao_s: percurso.duracao_s,
          distancia_m: percurso.distancia_m,
          velocidade_media_ms: percurso.velocidade_media_ms,
          velocidade_maxima_ms: percurso.velocidade_maxima_ms,
          modo: percurso.modo,
          parado_s: percurso.parado_s
        }
      end

    json(conn, %{percursos: percursos})
  end

  def tracado(conn, %{"id" => id}) do
    with {:ok, pontos} <- Percursos.tracado(conn.assigns.aparelho, id) do
      json(conn, %{pontos: pontos})
    end
  end
end
