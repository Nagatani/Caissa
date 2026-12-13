defmodule CaissaWeb.UserSocket do
  @moduledoc """
  WebSocket entrypoint for external frontends (HTML/JS, SPAs, mobile apps)
  connecting to Caissa over Phoenix Channels.
  """

  use Phoenix.Socket

  channel "lobby", CaissaWeb.LobbyChannel
  channel "room:*", CaissaWeb.RoomChannel

  @impl true
  def connect(_params, socket, _connect_info) do
    {:ok, socket}
  end

  @impl true
  def id(_socket), do: nil
end
