defmodule CaissaServer.Router do
  use Phoenix.Router, helpers: false

  import CaissaWeb.Router
  import Phoenix.Controller
  import Phoenix.LiveView.Router
  import Plug.Conn

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {CaissaServer.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  scope "/" do
    pipe_through :browser

    caissa_live "/"
  end

  caissa_api "/api"

  get "/health", CaissaServer.HealthController, :index

  # Not in production: anyone could see it
  if Application.compile_env(:caissa_server, :dev_routes) do
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: CaissaServer.Telemetry
    end
  end
end
