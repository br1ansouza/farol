defmodule Farol.Application do
  # See https://elixir.hexdocs.pm/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    Farol.Banco.iniciar()

    children = [
      FarolWeb.Telemetry,
      Farol.Repo,
      {DNSCluster, query: Application.get_env(:farol, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: Farol.PubSub},
      Farol.Acesso.Limite,
      Farol.Memoria,
      {Task.Supervisor, name: Farol.Tarefas},
      FarolWeb.Endpoint
    ]

    # Nos testes a limpeza e o encerramento de percurso são chamados à mão,
    # dentro da transação de cada teste.
    children =
      if Application.get_env(:farol, :tarefas_automaticas, true),
        do: children ++ [Farol.Localizacao.Limpeza, Farol.Percursos.Encerramento],
        else: children

    # See https://elixir.hexdocs.pm/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: Farol.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    FarolWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
