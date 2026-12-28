import Config

# config/runtime.exs is executed for all environments, including
# during releases. It is executed after compilation and before the
# system starts, so it is typically used to load production configuration
# and secrets from environment variables or elsewhere. Do not define
# any compile-time configuration in here, as it won't be applied.
# The block below contains prod specific runtime configuration.

# ## Using releases
#
# If you use `mix release`, you need to explicitly enable the server
# by passing the PHX_SERVER=true when you start it:
#
#     PHX_SERVER=true bin/caissa_server start
#
# Alternatively, you can use `mix phx.gen.release` to generate a `bin/server`
# script that automatically sets the env var above.
if System.get_env("PHX_SERVER") do
  config :caissa_server, CaissaServer.Endpoint, server: true
end

config :caissa_server, CaissaServer.Endpoint,
  http: [port: String.to_integer(System.get_env("PORT", "4000"))]

if allowed_origins_env = System.get_env("CAISSA_ALLOWED_ORIGINS") do
  entries =
    allowed_origins_env
    |> String.split(",", trim: true)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))

  parsed_origins =
    cond do
      entries == [] -> []
      "*" in entries -> :any
      true -> entries
    end

  config :caissa, :allowed_origins, parsed_origins
end

if max_rooms_env = System.get_env("CAISSA_MAX_ROOMS") do
  case Integer.parse(max_rooms_env) do
    {max_rooms, ""} when max_rooms > 0 ->
      config :caissa, :max_rooms, max_rooms

    _ ->
      :ok
  end
end

for {env, key} <- [
      {"CAISSA_MAX_ROOMS_PER_IP", :max_rooms_per_owner},
      {"CAISSA_ROOM_CREATE_LIMIT", :room_create_limit}
    ],
    value = System.get_env(env) do
  case Integer.parse(value) do
    {limit, ""} when limit > 0 ->
      config :caissa, [{key, if(key == :room_create_limit, do: [limit: limit], else: limit)}]

    _ ->
      :ok
  end
end

# Only name a header that your proxy always sets itself; clients can forge any other.
# Not needed on Fly.io.
client_ip_header = String.trim(System.get_env("CAISSA_CLIENT_IP_HEADER", ""))

if client_ip_header != "" do
  config :caissa, :client_ip_header, String.downcase(client_ip_header)
end

# A directory that outlives the server, such as a volume. Rooms are saved there and go on
# after a restart.
rooms_dir = String.trim(System.get_env("CAISSA_ROOMS_DIR", ""))
if rooms_dir != "", do: config(:caissa, :rooms_dir, rooms_dir)

if api_key_env = System.get_env("CAISSA_API_KEY") do
  trimmed = String.trim(api_key_env)
  if trimmed != "", do: config(:caissa, :api_key, trimmed)
end

if rate_limit_env = System.get_env("CAISSA_RATE_LIMIT_MAX_REQUESTS") do
  case Integer.parse(rate_limit_env) do
    {limit, ""} when limit > 0 ->
      config :caissa, :api_rate_limit, limit: limit, window_ms: :timer.minutes(1)

    _ ->
      :ok
  end
end

if config_env() == :dev do
  # Reload browser tabs when matching files change.
  config :caissa_server, CaissaServer.Endpoint,
    live_reload: [
      web_console_logger: true,
      patterns: [
        # Static assets, except user uploads
        ~r"priv/static/(?!uploads/).*\.(js|css|png|jpeg|jpg|gif|svg)$",
        # Pages and boards, here and in the library
        ~r"lib/.*\.(ex|heex|css)$"
      ]
    ]
end

if config_env() == :prod do
  # The secret key base is used to sign/encrypt cookies and other secrets.
  # A default value is used in config/dev.exs and config/test.exs but you
  # want to use a different value for prod and you most likely don't want
  # to check this value into version control, so we use an environment
  # variable instead.
  secret_key_base =
    System.get_env("SECRET_KEY_BASE") ||
      raise """
      environment variable SECRET_KEY_BASE is missing.
      You can generate one by calling: mix phx.gen.secret
      """

  host = System.get_env("PHX_HOST") || "example.com"

  config :caissa_server, :dns_cluster_query, System.get_env("DNS_CLUSTER_QUERY")

  config :caissa_server, CaissaServer.Endpoint,
    url: [host: host, port: 443, scheme: "https"],
    http: [
      # Enable IPv6 and bind on all interfaces.
      # Set it to  {0, 0, 0, 0, 0, 0, 0, 1} for local network only access.
      # See the documentation on https://bandit.hexdocs.pm/Bandit.html#t:options/0
      # for details about using IPv6 vs IPv4 and loopback vs public addresses.
      ip: {0, 0, 0, 0, 0, 0, 0, 0}
    ],
    secret_key_base: secret_key_base

  # ## SSL Support
  #
  # To get SSL working, you will need to add the `https` key
  # to your endpoint configuration:
  #
  #     config :caissa_server, CaissaServer.Endpoint,
  #       https: [
  #         ...,
  #         port: 443,
  #         cipher_suite: :strong,
  #         keyfile: System.get_env("SOME_APP_SSL_KEY_PATH"),
  #         certfile: System.get_env("SOME_APP_SSL_CERT_PATH")
  #       ]
  #
  # The `cipher_suite` is set to `:strong` to support only the
  # latest and more secure SSL ciphers. This means old browsers
  # and clients may not be supported. You can set it to
  # `:compatible` for wider support.
  #
  # `:keyfile` and `:certfile` expect an absolute path to the key
  # and cert in disk or a relative path inside priv, for example
  # "priv/ssl/server.key". For all supported SSL configuration
  # options, see https://plug.hexdocs.pm/Plug.SSL.html#configure/1
  #
  # We also recommend setting `force_ssl` in your config/prod.exs,
  # ensuring no data is ever sent via http, always redirecting to https:
  #
  #     config :caissa_server, CaissaServer.Endpoint,
  #       force_ssl: [hsts: true]
  #
  # Check `Plug.SSL` for all available options in `force_ssl`.
end
