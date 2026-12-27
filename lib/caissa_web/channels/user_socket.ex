defmodule CaissaWeb.UserSocket do
  @moduledoc """
  WebSocket entrypoint for external frontends (HTML/JS, SPAs, mobile apps)
  connecting to Caissa over Phoenix Channels.
  """

  use Phoenix.Socket

  alias CaissaWeb.ClientIP
  alias CaissaWeb.Plugs.ApiAuth
  alias CaissaWeb.RateLimiter

  # Failed API key attempts allowed per IP
  @auth_failure_limit 10
  @auth_failure_window_ms :timer.minutes(1)

  channel "lobby", CaissaWeb.LobbyChannel
  channel "room:*", CaissaWeb.RoomChannel

  @impl true
  def connect(params, socket, connect_info) do
    client_ip = ClientIP.get(connect_info[:x_headers])

    cond do
      RateLimiter.exceeded?(
        :socket_auth_failure,
        client_ip,
        @auth_failure_limit,
        @auth_failure_window_ms
      ) ->
        :error

      ApiAuth.authorized?(Map.get(params, "api_key")) ->
        {:ok, assign(socket, :client_ip, client_ip)}

      true ->
        RateLimiter.check_rate(
          :socket_auth_failure,
          client_ip,
          @auth_failure_limit,
          @auth_failure_window_ms
        )

        :error
    end
  end

  @impl true
  def id(_socket), do: nil
end
