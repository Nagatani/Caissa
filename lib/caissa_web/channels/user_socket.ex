defmodule CaissaWeb.UserSocket do
  @moduledoc """
  WebSocket entrypoint for external frontends (HTML/JS, SPAs, mobile apps)
  connecting to Caissa over Phoenix Channels.
  """

  use Phoenix.Socket

  alias CaissaWeb.Plugs.ApiAuth

  channel "lobby", CaissaWeb.LobbyChannel
  channel "room:*", CaissaWeb.RoomChannel

  @impl true
  def connect(params, socket, _connect_info) do
    if ApiAuth.authorized?(Map.get(params, "api_key")) do
      {:ok, socket}
    else
      :error
    end
  end

  @impl true
  def id(_socket), do: nil
end
