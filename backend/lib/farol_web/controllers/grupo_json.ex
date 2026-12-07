defmodule FarolWeb.GrupoJSON do
  alias Farol.Localizacao.Estado

  def grupo(%{grupo: grupo, aparelhos: aparelhos, aceita_novos: aceita_novos}, este_id) do
    %{
      nome: grupo.nome,
      trancado: grupo.trancado,
      aceita_novos: aceita_novos,
      tranca_sozinho_em: grupo.tranca_sozinho_em,
      aparelhos:
        for aparelho <- aparelhos do
          %{
            id: aparelho.id,
            nome: aparelho.nome,
            foto_hash: aparelho.foto_hash,
            pausado: aparelho.pausado,
            estado: Estado.de(aparelho),
            entrou_em: aparelho.inserted_at,
            este: aparelho.id == este_id
          }
        end
    }
  end

  def entrada(%{grupo: grupo, aparelho: aparelho}) do
    %{aparelho_id: aparelho.id, grupo: %{nome: grupo.nome}}
  end
end
