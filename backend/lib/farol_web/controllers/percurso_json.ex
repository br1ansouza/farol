defmodule FarolWeb.PercursoJSON do
  @moduledoc "O percurso no formato entregue ao app."

  alias Farol.Percursos.Percurso

  def resumo(%Percurso{} = percurso) do
    %{
      id: percurso.id,
      inicio_em: percurso.inicio_em,
      # Nulo enquanto o percurso está em andamento.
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
end
