defmodule CaissaWeb.HealthController do
  @moduledoc """
  Lightweight health-check endpoint for cloud load balancers (e.g. Fly.io).
  """

  use CaissaWeb, :controller

  def index(conn, _params) do
    json(conn, %{status: "ok"})
  end
end
