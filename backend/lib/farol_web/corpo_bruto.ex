defmodule FarolWeb.CorpoBruto do
  @moduledoc """
  Guarda o corpo exatamente como chegou, antes do JSON ser interpretado: a
  assinatura do aparelho cobre esses bytes.
  """

  def ler(conn, opcoes) do
    case Plug.Conn.read_body(conn, opcoes) do
      {:ok, corpo, conn} -> {:ok, corpo, guardar(conn, corpo)}
      {:more, corpo, conn} -> {:more, corpo, guardar(conn, corpo)}
      erro -> erro
    end
  end

  def de(conn),
    do: conn.private[:corpo_bruto] |> List.wrap() |> Enum.reverse() |> IO.iodata_to_binary()

  defp guardar(conn, parte) do
    Plug.Conn.put_private(conn, :corpo_bruto, [parte | List.wrap(conn.private[:corpo_bruto])])
  end
end
