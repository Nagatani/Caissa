defmodule CaissaWeb.ChannelCase do
  @moduledoc """
  This module defines the test case to be used by channel tests.
  """

  use ExUnit.CaseTemplate

  using do
    quote do
      import Phoenix.ChannelTest
      import CaissaWeb.ChannelCase

      @endpoint CaissaWeb.TestEndpoint
    end
  end

  setup _tags do
    :ok
  end
end
