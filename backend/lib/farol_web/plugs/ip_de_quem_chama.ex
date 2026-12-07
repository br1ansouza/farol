defmodule FarolWeb.Plugs.IpDeQuemChama do
  @moduledoc """
  Atrás de um proxy confiável, o endereço de quem chama vem em `x-forwarded-for`.

  Vale o **último** endereço da lista: é o que o proxy acrescentou. Os anteriores
  vêm do próprio cliente e podem ser inventados, então não servem para limitar
  tentativas.
  """

  @behaviour Plug

  @impl true
  def init(opcoes), do: opcoes

  @impl true
  def call(conn, _opcoes) do
    if Application.get_env(:farol, :proxy_confiavel, false) do
      case ultimo_endereco(Plug.Conn.get_req_header(conn, "x-forwarded-for")) do
        {:ok, ip} -> %{conn | remote_ip: ip}
        :error -> conn
      end
    else
      conn
    end
  end

  defp ultimo_endereco([]), do: :error

  defp ultimo_endereco(cabecalhos) do
    cabecalhos
    |> List.last()
    |> String.split(",")
    |> List.last()
    |> String.trim()
    |> String.to_charlist()
    |> :inet.parse_strict_address()
    |> case do
      {:ok, ip} -> {:ok, ip}
      {:error, _} -> :error
    end
  end
end
