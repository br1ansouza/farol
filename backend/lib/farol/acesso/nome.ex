defmodule Farol.Acesso.Nome do
  @moduledoc """
  Limpa nomes digitados por pessoas (grupo, aparelho). Aceita emoji; conta
  grafemas, não bytes; remove caractere de controle e de direção de texto.
  """

  @maximo 40
  # Controles, separadores de linha e marcas de direção (LRM, RLM, embeds, isolates).
  @proibidos ~r/[\p{Cc}\p{Cf}\x{2028}\x{2029}]/u
  # Dentro de \p{Cf}, só estes dois são necessários: juntam e variam emoji.
  @juntador "\u200D"
  @marcador "\uE000"

  @spec limpar(term()) :: {:ok, String.t()} | :error
  def limpar(texto) when is_binary(texto) do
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

      if limpo != "" and String.length(limpo) <= @maximo, do: {:ok, limpo}, else: :error
    else
      :error
    end
  end

  def limpar(_), do: :error
end
