defmodule CaissaWeb.LobbyChannel do
  @moduledoc """
  Phoenix Channel for real-time lobby room listing and room creation
  from external frontends.
  """

  use CaissaWeb, :channel

  alias Caissa.Games
  alias Caissa.Room.Manager
  alias CaissaWeb.ClientIP
  alias CaissaWeb.RoomCreation
  alias CaissaWeb.RoomSerializer

  @impl true
  def join("lobby", _params, socket) do
    Manager.subscribe_lobby()

    payload = %{
      games: Enum.map(Games.list_games(), &RoomSerializer.serialize_game/1),
      rooms: Enum.map(Manager.list_rooms(), &RoomSerializer.serialize_room/1)
    }

    {:ok, payload, socket}
  end

  @impl true
  def handle_in("create_room", params, socket) when is_map(params) do
    default_game_id = Games.metadata(Games.default_game()).id
    game_id = Map.get(params, "game_id", default_game_id)

    client_ip = Map.get(socket.assigns, :client_ip) || ClientIP.get(nil)

    with {:ok, room_id} <- RoomCreation.create(client_ip, game_id),
         {:ok, snapshot} <- Manager.get_room_state(room_id) do
      reply = %{
        room_id: room_id,
        room: RoomSerializer.serialize_room(snapshot)
      }

      {:reply, {:ok, reply}, socket}
    else
      {:error, reason} ->
        {:reply, {:error, %{reason: RoomSerializer.format_error(reason)}}, socket}
    end
  end

  def handle_in("create_room", _params, socket) do
    {:reply, {:error, %{reason: "invalid_params"}}, socket}
  end

  def handle_in(_event, _payload, socket) do
    {:reply, {:error, %{reason: "unknown_event"}}, socket}
  end

  @impl true
  def handle_info({:room_updated, snapshot}, socket) do
    push(socket, "room_updated", %{room: RoomSerializer.serialize_room(snapshot)})
    {:noreply, socket}
  end

  @impl true
  def handle_info({:room_closed, room_id}, socket) do
    push(socket, "room_closed", %{room_id: room_id})
    {:noreply, socket}
  end
end
