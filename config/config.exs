# Only used to work on Caissa itself. Apps that use the library have their own config, and
# never load this file.
import Config

config :phoenix, :json_library, Jason

if config_env() == :test do
  config :caissa, CaissaWeb.TestEndpoint,
    adapter: Bandit.PhoenixAdapter,
    http: [ip: {127, 0, 0, 1}, port: 4002],
    secret_key_base: String.duplicate("test", 16),
    live_view: [signing_salt: "test-salt"],
    pubsub_server: Caissa.PubSub,
    server: false

  # Bots act without a pause
  config :caissa, :bot_delay_ms, 0

  config :logger, level: :warning
  config :phoenix, :plug_init_mode, :runtime
  config :phoenix_live_view, enable_expensive_runtime_checks: true
  config :phoenix, sort_verified_routes_query_params: true
end
