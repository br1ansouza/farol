defmodule FarolWeb.ChannelCase do
  @moduledoc false
  use ExUnit.CaseTemplate

  using do
    quote do
      import Phoenix.ChannelTest
      import FarolWeb.ChannelCase

      @endpoint FarolWeb.Endpoint
    end
  end

  setup tags do
    Farol.DataCase.setup_sandbox(tags)
    :ok
  end
end
