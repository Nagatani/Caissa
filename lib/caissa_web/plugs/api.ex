defmodule CaissaWeb.Plugs.API do
  @moduledoc false
  # Everything a request to the JSON API goes through (see CaissaWeb.Router.caissa_api/1)

  use Plug.Builder

  plug CaissaWeb.Plugs.CORS
  # Before ApiAuth, so failed API key attempts are limited too
  plug CaissaWeb.Plugs.RateLimit
  plug CaissaWeb.Plugs.ApiAuth
  plug :accepts_json

  defp accepts_json(conn, _opts), do: Phoenix.Controller.accepts(conn, ["json"])
end
