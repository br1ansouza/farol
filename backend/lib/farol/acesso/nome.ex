defmodule Farol.Acesso.Nome do
  @moduledoc """
  Limpa nomes digitados por pessoas (grupo, aparelho). Aceita emoji; conta
  grafemas, não bytes; remove caractere de controle e de direção de texto.
  """

  @maximo 40
  # Um grafema pode empilhar marcas combinantes sem fim; o teto em bytes impede
  # nome de 40 "letras" que ocupa a tela inteira e estoura a coluna do banco.
  @maximo_de_bytes 160
  # Antes de normalizar: não gasta trabalho com texto que nunca caberia.
  @maximo_bruto 1_000
  # Controles, separadores de linha e marcas de direção (LRM, RLM, embeds, isolates).
  @proibidos ~r/[\p{Cc}\p{Cf}\x{2028}\x{2029}]/u
  # Dentro de \p{Cf}, só estes dois são necessários: juntam e variam emoji.
  @juntador "\u200D"
  @marcador "\uE000"

  @spec limpar(term()) :: {:ok, String.t()} | :error
  def limpar(texto) when is_binary(texto) and byte_size(texto) <= @maximo_bruto do
    if String.valid?(texto) do
      limpo =
        texto
        |> String.normalize(:nfc)
        |> String.replace(@marcador, "")
        |> String.replace(@juntador, @marcador)
        |> String.replace(@proibidos, "")
        |> String.replace(@marcador, @juntador)
        |> String.replace(~r/\s+/u, " ")
        |> String.trim()

      if limpo != "" and String.length(limpo) <= @maximo and byte_size(limpo) <= @maximo_de_bytes,
        do: {:ok, limpo},
        else: :error
    else
      :error
    end
  end

  def limpar(_), do: :error

  @doc """
  Nome de aparelho: o mesmo cuidado, e não pode ser o nome do app. É o nome do
  aparelho que aparece como remetente na notificação de recado, e "Farol" é o
  título dos avisos do próprio app.
  """
  @spec de_aparelho(term()) :: {:ok, String.t()} | :error
  def de_aparelho(texto) do
    with {:ok, limpo} <- limpar(texto),
         false <- String.downcase(limpo) == "farol" do
      {:ok, limpo}
    else
      _ -> :error
    end
  end
end
