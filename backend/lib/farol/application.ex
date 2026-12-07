defmodule Farol.Application do
  # See https://elixir.hexdocs.pm/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      FarolWeb.Telemetry,
      Farol.Repo,
      {DNSCluster, query: Application.get_env(:farol, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: Farol.PubSub},
      Farol.Acesso.Limite,
      # Start a worker by calling: Farol.Worker.start_link(arg)
      # {Farol.Worker, arg},
      # Start to serve requests, typically the last entry
      FarolWeb.Endpoint
    ]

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
