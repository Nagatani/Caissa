defmodule CaissaWeb.RoomChannel do
  @moduledoc """
  Phoenix Channel for joining a game room, sending player actions, resetting
  for a rematch, and receiving real-time room state updates.
  """

  use CaissaWeb, :channel

  alias Caissa.Room.Manager
  alias CaissaWeb.RoomSerializer

  @random_titles ~w(Knight Rook Bishop Queen King Pawn Tactician Strategist)

  @impl true
  def join("room:" <> room_id, params, socket) do
    player_id = resolve_player_id(Map.get(params, "player_id"))
    player_name = resolve_player_name(Map.get(params, "name"))

    case Manager.join_room(room_id, %{id: player_id, name: player_name}) do
      {:ok, snapshot} ->
        Manager.subscribe_room(room_id)

        socket =
          socket
          |> assign(:room_id, room_id)
          |> assign(:player_id, player_id)
          |> assign(:role_mode, :player)
          |> assign(:game_module, snapshot.game_module)

        reply = %{
          player_id: player_id,
          role_mode: "player",
          room: RoomSerializer.serialize_room(snapshot)
        }

        {:ok, reply, socket}

      {:error, :room_full} ->
        case Manager.get_room_state(room_id) do
          {:ok, snapshot} ->
            Manager.subscribe_room(room_id)

            socket =
              socket
              |> assign(:room_id, room_id)
              |> assign(:player_id, player_id)
              |> assign(:role_mode, :spectator)
              |> assign(:game_module, snapshot.game_module)

            reply = %{
              player_id: player_id,
              role_mode: "spectator",
              room: RoomSerializer.serialize_room(snapshot)
            }

            {:ok, reply, socket}

          {:error, :room_not_found} ->
            {:error, %{reason: "room_not_found"}}
        end

      {:error, :room_not_found} ->
        {:error, %{reason: "room_not_found"}}
    end
  end

  @impl true
  def handle_in("action", payload, socket) when is_map(payload) do
    if socket.assigns.role_mode != :player do
      {:reply, {:error, %{reason: "spectator_cannot_act"}}, socket}
    else
      with {:ok, action} <- RoomSerializer.parse_action(socket.assigns.game_module, payload),
           {:ok, snapshot} <-
             Manager.perform_action(socket.assigns.room_id, socket.assigns.player_id, action) do
        {:reply, {:ok, %{room: RoomSerializer.serialize_room(snapshot)}}, socket}
      else
        {:error, reason} ->
          {:reply, {:error, %{reason: RoomSerializer.format_error(reason)}}, socket}
      end
    end
  end

  def handle_in("action", _payload, socket) do
    {:reply, {:error, %{reason: "invalid_action"}}, socket}
  end

  @impl true
  def handle_in("reset", _payload, socket) do
    if socket.assigns.role_mode != :player do
      {:reply, {:error, %{reason: "spectator_cannot_reset"}}, socket}
    else
      case Manager.reset_room(socket.assigns.room_id) do
        {:ok, snapshot} ->
          {:reply, {:ok, %{room: RoomSerializer.serialize_room(snapshot)}}, socket}

        {:error, reason} ->
          {:reply, {:error, %{reason: RoomSerializer.format_error(reason)}}, socket}
      end
    end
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

  # Private helpers

  defp resolve_player_id(id) when is_binary(id) do
    trimmed = String.trim(id)
    if trimmed == "", do: generate_player_id(), else: String.slice(trimmed, 0, 64)
  end

  defp resolve_player_id(_), do: generate_player_id()

  defp generate_player_id do
    "p_" <> Base.url_encode64(:crypto.strong_rand_bytes(9), padding: false)
  end

  defp resolve_player_name(name) when is_binary(name) do
    trimmed = String.trim(name)
    if trimmed == "", do: generate_random_name(), else: String.slice(trimmed, 0, 24)
  end

  defp resolve_player_name(_), do: generate_random_name()

  defp generate_random_name do
    "#{Enum.random(@random_titles)}-#{Enum.random(10..99)}"
  end
end
