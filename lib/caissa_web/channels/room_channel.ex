defmodule CaissaWeb.RoomChannel do
  @moduledoc """
  Phoenix Channel for joining a game room, sending player actions, starting and
  rematching, leaving a seat, and receiving real-time room state updates.
  """

  use CaissaWeb, :channel

  alias Caissa.Room.Manager
  alias CaissaWeb.{RoomSerializer, Seat}

  @impl true
  def join("room:" <> room_id, params, socket) do
    player = Seat.player(socket, room_id, params["reconnect_token"], params["name"])

    # Subscribe before reading the state so no update is missed in between
    Manager.subscribe_room(room_id)

    case Manager.join_room(room_id, player, connection: self()) do
      {:ok, snapshot} ->
        reply = %{
          player_id: player.id,
          reconnect_token: Seat.sign(socket, room_id, player.id),
          role_mode: "player",
          room: RoomSerializer.serialize_room(snapshot, player.id)
        }

        {:ok, reply, assign_room(socket, snapshot, player.id, :player)}

      {:error, reason} when reason in [:room_full, :game_in_progress] ->
        join_as_spectator(room_id, player.id, socket)

      {:error, reason} ->
        {:error, %{reason: RoomSerializer.format_error(reason)}}
    end
  end

  @impl true
  def handle_in("action", payload, socket) when is_map(payload) do
    if socket.assigns.role_mode == :player do
      with {:ok, action} <- RoomSerializer.parse_action(socket.assigns.game_module, payload) do
        Manager.perform_action(socket.assigns.room_id, socket.assigns.player_id, action)
      end
      |> respond(socket)
    else
      respond({:error, :spectator_cannot_act}, socket)
    end
  end

  def handle_in("action", _payload, socket), do: respond({:error, :invalid_action}, socket)

  def handle_in("start", _payload, socket) do
    if socket.assigns.role_mode == :player do
      respond(Manager.start_game(socket.assigns.room_id, socket.assigns.player_id), socket)
    else
      respond({:error, :spectator_cannot_start}, socket)
    end
  end

  def handle_in("reset", _payload, socket) do
    if socket.assigns.role_mode == :player do
      respond(Manager.reset_room(socket.assigns.room_id, socket.assigns.player_id), socket)
    else
      respond({:error, :spectator_cannot_reset}, socket)
    end
  end

  def handle_in("add_bot", _payload, socket) do
    respond(Manager.add_bot(socket.assigns.room_id, socket.assigns.player_id), socket)
  end

  def handle_in("remove_bot", %{"player_id" => bot_id}, socket) when is_binary(bot_id) do
    result = Manager.remove_bot(socket.assigns.room_id, socket.assigns.player_id, bot_id)
    respond(result, socket)
  end

  def handle_in("remove_bot", _payload, socket), do: respond({:error, :invalid_params}, socket)

  # Gives up the seat; the client keeps receiving updates as a spectator
  def handle_in("leave", _payload, socket) do
    if socket.assigns.role_mode == :player do
      result = Manager.leave_room(socket.assigns.room_id, socket.assigns.player_id)
      respond(result, assign(socket, :role_mode, :spectator))
    else
      respond({:error, :not_a_player}, socket)
    end
  end

  def handle_in(_event, _payload, socket), do: respond({:error, :unknown_event}, socket)

  @impl true
  def handle_info({:room_updated, snapshot}, socket) do
    push(socket, "room_updated", %{room: serialize(snapshot, socket)})
    {:noreply, socket}
  end

  @impl true
  def handle_info({:room_closed, room_id}, socket) do
    push(socket, "room_closed", %{room_id: room_id})
    {:noreply, socket}
  end

  # Private helpers

  defp join_as_spectator(room_id, player_id, socket) do
    case Manager.get_room_state(room_id) do
      {:ok, snapshot} ->
        reply = %{
          player_id: player_id,
          role_mode: "spectator",
          room: RoomSerializer.serialize_room(snapshot)
        }

        {:ok, reply, assign_room(socket, snapshot, player_id, :spectator)}

      {:error, reason} ->
        {:error, %{reason: RoomSerializer.format_error(reason)}}
    end
  end

  defp assign_room(socket, snapshot, player_id, role_mode) do
    socket
    |> assign(:room_id, snapshot.room_id)
    |> assign(:player_id, player_id)
    |> assign(:role_mode, role_mode)
    |> assign(:game_module, snapshot.game_module)
  end

  defp serialize(snapshot, %{assigns: %{role_mode: :player, player_id: player_id}}) do
    RoomSerializer.serialize_room(snapshot, player_id)
  end

  defp serialize(snapshot, _socket), do: RoomSerializer.serialize_room(snapshot)

  defp respond({:ok, snapshot}, socket) do
    {:reply, {:ok, %{room: serialize(snapshot, socket)}}, socket}
  end

  defp respond({:error, reason}, socket) do
    {:reply, {:error, %{reason: RoomSerializer.format_error(reason)}}, socket}
  end
end
