defmodule Farol.Repo do
  use Ecto.Repo,
    otp_app: :farol,
    adapter: Ecto.Adapters.Postgres
end
