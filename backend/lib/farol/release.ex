defmodule Farol.Release do
  @moduledoc """
  Used for executing DB release tasks when run in production without Mix
  installed.
  """
  @app :farol

  def migrate do
    load_app()
    usar_conexao_direta()

    for repo <- repos() do
      {:ok, _, _} = Ecto.Migrator.with_repo(repo, &Ecto.Migrator.run(&1, :up, all: true))
    end
  end

  def rollback(repo, version) do
    load_app()
    usar_conexao_direta()
    {:ok, _, _} = Ecto.Migrator.with_repo(repo, &Ecto.Migrator.run(&1, :down, to: version))
  end

  # O servidor pode falar com o banco por um pooler; a migração, não: ela segura
  # trava e cria extensão, e para isso usa a conexão direta, se houver uma.
  defp usar_conexao_direta do
    url = Application.get_env(@app, :database_url_direta)

    if is_binary(url) and url != "" do
      for repo <- repos() do
        opcoes = Application.get_env(@app, repo, [])
        Application.put_env(@app, repo, Keyword.put(opcoes, :url, url))
      end
    end

    :ok
  end

  defp repos do
    Application.fetch_env!(@app, :ecto_repos)
  end

  defp load_app do
    # Many platforms require SSL when connecting to the database
    Application.ensure_all_started(:ssl)
    Application.ensure_loaded(@app)
  end
end
