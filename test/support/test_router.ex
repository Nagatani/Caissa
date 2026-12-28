defmodule CaissaWeb.TestRouter do
  @moduledoc "Mounts Caissa at the root, and again below a path with every option."

  use Phoenix.Router, helpers: false

  import CaissaWeb.Router
  import Phoenix.Controller
  import Phoenix.LiveView.Router
  import Plug.Conn

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :protect_from_forgery
  end

  scope "/" do
    pipe_through :browser

    caissa_live "/"
  end

  scope "/nested", SomeApp do
    pipe_through :browser

    caissa_live "/games",
      as: :nested,
      title: "Arcade",
      on_mount: CaissaWeb.TestMount

    caissa_live "/plain", as: :plain, layout: {CaissaWeb.TestLayouts, :games}
  end

  caissa_api "/api"
end
