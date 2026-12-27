defmodule Caissa.Room.Server do
  @moduledoc """
  GenServer representing a single game room (`1 room = 1 process`).

  Uses `restart: :transient` so rooms that shut down normally (e.g., due to idle
  timeout) are not restarted, while unexpected crashes can be recovered by the supervisor.
  """

  use GenServer, restart: :transient

  alias Caissa.Games
  alias Caissa.Room.OwnerRegistry
  alias Caissa.Room.Registry, as: RoomRegistry

  @default_idle_timeout_ms :timer.minutes(30)
  @default_empty_timeout_ms :timer.minutes(5)
  @pubsub Caissa.PubSub

  defstruct [
    :room_id,
    :game_module,
    :game_state,
    :created_at,
    :idle_timeout_ms,
    :empty_timeout_ms,
    :timeout_ref,
    players: [],
    status: :waiting,
    game_result: nil
  ]

  @type status :: :waiting | :playing | :finished

  @type player :: %{
          id: String.t(),
          name: String.t(),
          role: atom(),
          joined_at: DateTime.t()
        }

  @type snapshot :: %{
          room_id: String.t(),
          game_module: module(),
          game_metadata: map(),
          players: [player()],
          max_players: pos_integer(),
          min_players: pos_integer(),
          game_state: term(),
          status: status(),
          game_result: Caissa.Game.Behaviour.status() | nil,
          created_at: DateTime.t()
        }

  # Client API

  def start_link(opts) when is_list(opts) do
    room_id = Keyword.fetch!(opts, :room_id)
    GenServer.start_link(__MODULE__, opts, name: RoomRegistry.via_tuple(room_id))
  end

  @spec get_state(String.t() | pid()) :: snapshot()
  def get_state(room_or_pid) do
    GenServer.call(via_or_pid(room_or_pid), :get_state)
  end

  @spec join(String.t() | pid(), %{id: String.t(), name: String.t()}) ::
          {:ok, snapshot()} | {:error, atom()}
  def join(room_or_pid, %{id: _id, name: _name} = player) do
    GenServer.call(via_or_pid(room_or_pid), {:join, player})
  end

  @spec perform_action(String.t() | pid(), String.t(), term()) ::
          {:ok, snapshot()} | {:error, atom() | String.t()}
  def perform_action(room_or_pid, player_id, action) do
    GenServer.call(via_or_pid(room_or_pid), {:action, player_id, action})
  end

  @spec reset(String.t() | pid(), String.t()) :: {:ok, snapshot()} | {:error, atom()}
  def reset(room_or_pid, player_id) do
    GenServer.call(via_or_pid(room_or_pid), {:reset, player_id})
  end

  @doc """
  Returns the internal PubSub topic for a specific room.

  The `caissa:` prefix keeps it distinct from the `"room:<id>"` Phoenix Channel topic.
  Channel processes are subscribed to their own topic automatically, so sharing the
  name on the same PubSub server would deliver every update twice.
  """
  @spec room_topic(String.t()) :: String.t()
  def room_topic(room_id), do: "caissa:room:#{room_id}"

  @doc """
  Returns the internal PubSub topic for lobby-wide room updates.

  See `room_topic/1` for why it differs from the `"lobby"` Channel topic.
  """
  @spec lobby_topic() :: String.t()
  def lobby_topic, do: "caissa:lobby"

  # Server Callbacks

  @impl true
  def init(opts) do
    room_id = Keyword.fetch!(opts, :room_id)
    game_module = Keyword.get(opts, :game_module, Games.default_game())
    idle_timeout_ms = Keyword.get(opts, :idle_timeout_ms, @default_idle_timeout_ms)

    empty_timeout_ms =
      Keyword.get(
        opts,
        :empty_timeout_ms,
        min_timeout(idle_timeout_ms, @default_empty_timeout_ms)
      )

    initial_players = Keyword.get(opts, :initial_players, [])
    OwnerRegistry.register(Keyword.get(opts, :owner))

    state = %__MODULE__{
      room_id: room_id,
      game_module: game_module,
      game_state: nil,
      players: [],
      status: :waiting,
      game_result: nil,
      created_at: DateTime.utc_now(),
      idle_timeout_ms: idle_timeout_ms,
      empty_timeout_ms: empty_timeout_ms
    }

    state =
      Enum.reduce(initial_players, state, fn player, acc ->
        case do_join(acc, player) do
          {:ok, updated} -> updated
          {:error, _} -> acc
        end
      end)

    state = schedule_idle_timeout(state)
    broadcast_lobby(state)

    {:ok, state}
  end

  @impl true
  def handle_call(:get_state, _from, state) do
    {:reply, to_snapshot(state), state}
  end

  @impl true
  def handle_call({:join, player}, _from, state) do
    case do_join(state, player) do
      {:ok, new_state} ->
        # Must run on the joined state: an empty room uses the shorter empty_timeout_ms
        new_state = reset_idle_timeout(new_state)
        snapshot = to_snapshot(new_state)
        broadcast_room(new_state.room_id, {:room_updated, snapshot})
        broadcast_lobby(new_state)
        {:reply, {:ok, snapshot}, new_state}

      {:error, reason} ->
        {:reply, {:error, reason}, state}
    end
  end

  @impl true
  def handle_call({:action, player_id, action}, _from, %{status: :playing} = state) do
    case state.game_module.handle_action(state.game_state, player_id, action) do
      {:ok, new_game_state} ->
        result = state.game_module.check_status(new_game_state)
        new_status = if result == :ongoing, do: :playing, else: :finished

        new_state =
          reset_idle_timeout(%{
            state
            | game_state: new_game_state,
              status: new_status,
              game_result: result
          })

        snapshot = to_snapshot(new_state)
        broadcast_room(new_state.room_id, {:room_updated, snapshot})

        if new_status != state.status do
          broadcast_lobby(new_state)
        end

        {:reply, {:ok, snapshot}, new_state}

      {:error, reason} ->
        {:reply, {:error, reason}, state}
    end
  end

  @impl true
  def handle_call({:action, _player_id, _action}, _from, %{status: :waiting} = state) do
    {:reply, {:error, :game_not_started}, state}
  end

  @impl true
  def handle_call({:action, _player_id, _action}, _from, %{status: :finished} = state) do
    {:reply, {:error, :game_already_finished}, state}
  end

  @impl true
  def handle_call({:reset, player_id}, _from, %{status: :finished} = state) do
    cond do
      not Enum.any?(state.players, &(&1.id == player_id)) ->
        {:reply, {:error, :not_a_player}, state}

      not Games.valid_player_count?(state.game_module, length(state.players)) ->
        {:reply, {:error, :not_enough_players}, state}

      true ->
        new_game_state = state.game_module.init_state(%{players: state.players})
        updated_players = assign_roles(state.players, new_game_state)

        new_state =
          reset_idle_timeout(%{
            state
            | players: updated_players,
              game_state: new_game_state,
              status: :playing,
              game_result: :ongoing
          })

        snapshot = to_snapshot(new_state)
        broadcast_room(new_state.room_id, {:room_updated, snapshot})
        broadcast_lobby(new_state)
        {:reply, {:ok, snapshot}, new_state}
    end
  end

  @impl true
  def handle_call({:reset, _player_id}, _from, state) do
    {:reply, {:error, :game_not_finished}, state}
  end

  @impl true
  def handle_info({:timeout, ref, :idle_timeout}, %{timeout_ref: ref} = state) do
    Registry.unregister(Caissa.Room.Registry, state.room_id)
    broadcast_room(state.room_id, {:room_closed, state.room_id})
    Phoenix.PubSub.broadcast(@pubsub, lobby_topic(), {:room_closed, state.room_id})
    {:stop, :normal, state}
  end

  # A timer that fired just before being cancelled is already in the mailbox; ignore it.
  def handle_info({:timeout, _stale_ref, :idle_timeout}, state) do
    {:noreply, state}
  end

  # Private helpers

  defp via_or_pid(pid) when is_pid(pid), do: pid
  defp via_or_pid(room_id) when is_binary(room_id), do: RoomRegistry.via_tuple(room_id)

  defp do_join(state, %{id: player_id, name: name}) do
    {_min, max_players} = Games.player_bounds(state.game_module)

    cond do
      Enum.any?(state.players, &(&1.id == player_id)) ->
        updated_players =
          Enum.map(state.players, fn p ->
            if p.id == player_id and is_binary(name) and name != "" do
              %{p | name: name}
            else
              p
            end
          end)

        {:ok, %{state | players: updated_players}}

      length(state.players) >= max_players ->
        {:error, :room_full}

      true ->
        new_player = %{
          id: player_id,
          name: normalize_name(name, length(state.players) + 1),
          role: default_role(length(state.players) + 1),
          joined_at: DateTime.utc_now()
        }

        players = state.players ++ [new_player]
        {:ok, maybe_start_game(%{state | players: players})}
    end
  end

  defp maybe_start_game(%{status: :waiting} = state) do
    if Games.valid_player_count?(state.game_module, length(state.players)) do
      game_state = state.game_module.init_state(%{players: state.players})
      players = assign_roles(state.players, game_state)

      %{
        state
        | players: players,
          game_state: game_state,
          status: :playing,
          game_result: :ongoing
      }
    else
      state
    end
  end

  defp maybe_start_game(state), do: state

  defp assign_roles(players, %{marks_by_player: marks_by_player})
       when is_map(marks_by_player) do
    Enum.map(players, fn player ->
      case Map.fetch(marks_by_player, player.id) do
        {:ok, role} -> %{player | role: role}
        :error -> player
      end
    end)
  end

  defp assign_roles(players, _game_state), do: players

  defp default_role(1), do: :player_1
  defp default_role(2), do: :player_2
  defp default_role(3), do: :player_3
  defp default_role(4), do: :player_4
  defp default_role(_), do: :player

  defp normalize_name(name, index) when is_binary(name) do
    trimmed = String.trim(name)
    if trimmed == "", do: "Player #{index}", else: trimmed
  end

  defp normalize_name(_, index), do: "Player #{index}"

  defp to_snapshot(state) do
    {min_players, max_players} = Games.player_bounds(state.game_module)

    %{
      room_id: state.room_id,
      game_module: state.game_module,
      game_metadata: Games.metadata(state.game_module),
      players: state.players,
      min_players: min_players,
      max_players: max_players,
      game_state: state.game_state,
      status: state.status,
      game_result: state.game_result,
      created_at: state.created_at
    }
  end

  defp schedule_idle_timeout(state) do
    timeout_ms =
      if state.players == [] do
        state.empty_timeout_ms
      else
        state.idle_timeout_ms
      end

    case timeout_ms do
      :infinity ->
        state

      ms when is_integer(ms) and ms > 0 ->
        ref = :erlang.start_timer(ms, self(), :idle_timeout)
        %{state | timeout_ref: ref}
    end
  end

  defp min_timeout(:infinity, _default), do: :infinity
  defp min_timeout(ms, default) when is_integer(ms), do: min(ms, default)

  defp reset_idle_timeout(%{timeout_ref: ref} = state) when is_reference(ref) do
    :erlang.cancel_timer(ref)
    schedule_idle_timeout(%{state | timeout_ref: nil})
  end

  defp reset_idle_timeout(state), do: schedule_idle_timeout(state)

  defp broadcast_room(room_id, message) do
    Phoenix.PubSub.broadcast(@pubsub, room_topic(room_id), message)
  end

  defp broadcast_lobby(state) do
    Phoenix.PubSub.broadcast(@pubsub, lobby_topic(), {:room_updated, to_snapshot(state)})
  end
end
