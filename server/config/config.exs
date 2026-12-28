# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

# Secure by default: allow same-origin only unless overridden in dev.exs or CAISSA_ALLOWED_ORIGINS
config :caissa, allowed_origins: []

# Configure the endpoint
config :caissa_server, CaissaServer.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [html: CaissaServer.ErrorHTML, json: CaissaServer.ErrorJSON],
    layout: false
  ],
  pubsub_server: CaissaServer.PubSub,
  live_view: [signing_salt: "atrbTUEN"]

# Configure esbuild (the version is required)
config :esbuild,
  version: "0.25.4",
  caissa_server: [
    args:
      ~w(js/app.js --bundle --target=es2022 --outdir=../priv/static/assets/js --external:/fonts/* --external:/images/* --alias:@=. --alias:caissa=../../assets/js/caissa.js),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure Elixir's Logger
config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# The games in the lobby, in display order. The first one is the default.
# Restart the server after changing this list.
config :caissa, :games, [
  Caissa.Games.TicTacToe,
  Caissa.Games.Reversi,
  Caissa.Games.Chess,
  Caissa.Games.ConnectFour,
  Caissa.Games.ColorReversi,
  Caissa.Games.NumberPick
  # mix caissa.gen.game adds new games here
]

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
