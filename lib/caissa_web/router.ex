defmodule CaissaWeb.Router do
  use CaissaWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {CaissaWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  pipeline :api do
    plug CaissaWeb.Plugs.CORS
    # Before ApiAuth, so failed API key attempts are limited too
    plug CaissaWeb.Plugs.RateLimit, scope: :api, limit: 60, window_ms: 60_000
    plug CaissaWeb.Plugs.ApiAuth
    plug :accepts, ["json"]
  end

  scope "/", CaissaWeb do
    pipe_through :browser

    live "/", LobbyLive, :index
    live "/rooms/:id", RoomLive, :show
  end

  scope "/", CaissaWeb do
    get "/health", HealthController, :index
  end

  scope "/api", CaissaWeb.Api do
    pipe_through :api

    get "/games", GameController, :index
    get "/rooms", RoomController, :index
    post "/rooms", RoomController, :create
    get "/rooms/:id", RoomController, :show
    options "/*path", RoomController, :index
  end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:caissa, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: CaissaWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end
end
