defmodule CaissaServer.ConnCase do
  @moduledoc "Setup for tests that need a connection."

  use ExUnit.CaseTemplate

  using do
    quote do
      @endpoint CaissaServer.Endpoint

      import Phoenix.ConnTest
      import Plug.Conn
    end
  end

  setup _tags do
    {:ok, conn: Phoenix.ConnTest.build_conn()}
  end
end
