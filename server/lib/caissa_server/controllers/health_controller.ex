defmodule CaissaServer.HealthController do
  @moduledoc """
  Lightweight health-check endpoint for cloud load balancers (e.g. Fly.io).
  """

  use Phoenix.Controller, formats: [:json]

  def index(conn, _params) do
    json(conn, %{status: "ok"})
  end
end
