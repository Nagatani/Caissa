defmodule CaissaWeb.Router do
  @moduledoc """
  Routes to add to the router of your app:

      import CaissaWeb.Router

      scope "/" do
        pipe_through :browser

        caissa_live "/games"
      end

      # Only for external clients, see docs/external_frontend.md
      caissa_api "/api"
  """

  @doc """
  Adds the lobby at `path` and the rooms below it.

  Must go through your `:browser` pipeline.

  ## Options

    * `:title` - the name shown in the header (default: `"Caissa"`)
    * `:layout` - a layout of your app as `{MyAppWeb.Layouts, :games}`, which replaces the
      header and flash messages of Caissa. It gets `@inner_content` and `@flash`
    * `:on_mount` - `on_mount` hooks to run, for example to require a login
    * `:as` - name of the `live_session`, needed to mount Caissa more than once
      (default: `:caissa`)
  """
  defmacro caissa_live(path, opts \\ []) do
    # Hooks and layouts are only used at runtime, so do not recompile the router with them
    opts =
      if Macro.quoted_literal?(opts),
        do: Macro.prewalk(opts, &expand_alias(&1, __CALLER__)),
        else: opts

    quote bind_quoted: [path: path, opts: opts] do
      base = Phoenix.Router.scoped_path(__MODULE__, path)
      {name, session_opts} = CaissaWeb.Mount.live_session_options(base, opts)

      scope path, alias: false, as: false do
        import Phoenix.LiveView.Router, only: [live: 3, live_session: 3]

        live_session name, session_opts do
          live "/", CaissaWeb.LobbyLive, :index
          live "/rooms/:id", CaissaWeb.RoomLive, :show
        end

        get "/caissa-css/*path", CaissaWeb.Stylesheet, []
      end
    end
  end

  defp expand_alias({:__aliases__, _, _} = alias, env) do
    Macro.expand(alias, %{env | function: {:caissa_live, 2}})
  end

  defp expand_alias(other, _env), do: other

  @doc """
  Adds the JSON API at `path`.

  It checks the origin, limits requests per IP address and checks the API key by itself, so
  it needs no pipeline. Clients also need `CaissaWeb.Endpoint.caissa_socket/1`.
  """
  defmacro caissa_api(path) do
    quote bind_quoted: [path: path] do
      scope path, alias: false, as: false do
        pipe_through CaissaWeb.Plugs.API

        get "/games", CaissaWeb.API.GameController, :index
        get "/rooms", CaissaWeb.API.RoomController, :index
        post "/rooms", CaissaWeb.API.RoomController, :create
        get "/rooms/:id", CaissaWeb.API.RoomController, :show
        options "/*path", CaissaWeb.API.RoomController, :index
      end
    end
  end
end
