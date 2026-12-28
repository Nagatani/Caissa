defmodule Caissa.Room.Manager do
  @moduledoc """
  Public facade for creating, joining, querying, and interacting with game rooms.

  Encapsulates `Caissa.Room.Supervisor`, `Caissa.Room.Registry`, `Caissa.Room.Server`,
  and `Phoenix.PubSub` subscriptions for LiveViews and external callers.
  """

  alias Caissa.Games
  alias Caissa.Room.OwnerRegistry
  alias Caissa.Room.Registry, as: RoomRegistry
  alias Caissa.Room.Server
  alias Caissa.Room.Store
  alias Caissa.Room.Supervisor, as: RoomSupervisor

  @pubsub Caissa.PubSub
  @id_alphabet ~c"ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
  @default_max_rooms 500
  @default_max_rooms_per_owner 20

  @doc """
  Returns the configured maximum number of concurrent rooms.
  """
  @spec max_rooms() :: pos_integer() | :infinity
  def max_rooms do
    Application.get_env(:caissa, :max_rooms) || @default_max_rooms
  end

  @doc """
  Returns the configured maximum number of concurrent rooms per `:owner`.
  """
  @spec max_rooms_per_owner() :: pos_integer()
  def max_rooms_per_owner do
    Application.get_env(:caissa, :max_rooms_per_owner) || @default_max_rooms_per_owner
  end

  @doc """
  Creates a new game room process under `Caissa.Room.Supervisor`.

  ## Options
    * `:room_id` - Custom room ID (auto-generated 6-char ID if omitted)
    * `:game_module` - Module implementing `Caissa.Game.Behaviour` (defaults to `Caissa.Games.TicTacToe`)
    * `:game_id` - String game identifier resolved via `Caissa.Games.fetch_module/1`
    * `:creator` - Optional `%{id: id, name: name}` map to join immediately as Player 1
    * `:owner` - Optional key identifying who created the room. Limits concurrent rooms
      per owner to `max_rooms_per_owner/0`; never exposed in snapshots
    * `:idle_timeout_ms` - Idle timeout in milliseconds (defaults to 30 minutes)
    * `:empty_timeout_ms` - Timeout for rooms with 0 players (defaults to 5 minutes)
    * `:disconnect_timeout_ms` - How long a disconnected player keeps their seat (defaults to 1 minute)
  """
  @spec create_room(keyword()) :: {:ok, String.t()} | {:error, term()}
  def create_room(opts \\ []) do
    with :ok <- check_room_capacity(),
         :ok <- check_owner_capacity(Keyword.get(opts, :owner)),
         {:ok, game_module} <- resolve_game_module(opts) do
      room_id = Keyword.get_lazy(opts, :room_id, &generate_room_id/0)

      initial_players =
        case Keyword.get(opts, :creator) do
          %{id: _id, name: _name} = creator -> [creator]
          _ -> []
        end

      server_opts =
        [
          room_id: room_id,
          game_module: game_module,
          initial_players: initial_players
        ] ++
          maybe_opt(opts, :owner) ++
          maybe_opt(opts, :idle_timeout_ms) ++
          maybe_opt(opts, :empty_timeout_ms) ++
          maybe_opt(opts, :disconnect_timeout_ms)

      case RoomSupervisor.start_room(server_opts) do
        {:ok, _pid} -> {:ok, room_id}
        {:error, {:already_started, _pid}} -> {:error, :room_already_exists}
        {:error, reason} -> {:error, reason}
      end
    end
  end

  @doc """
  Joins a player to an existing room, or reconnects them to their seat.

  Pass `connection: pid` to tie the seat to a process such as a LiveView or Channel. Once
  it exits, the player has `:disconnect_timeout_ms` to come back. Without it the seat is
  held until `leave_room/2`.
  """
  @spec join_room(String.t(), %{id: String.t(), name: String.t()}, keyword()) ::
          {:ok, Server.snapshot()} | {:error, atom()}
  def join_room(room_id, %{id: _id, name: _name} = player, opts \\ []) when is_binary(room_id) do
    with {:ok, pid} <- fetch_room_pid(room_id) do
      safe_call(fn -> Server.join(pid, player, Keyword.get(opts, :connection)) end)
    end
  end

  @doc """
  Gives up a player's seat. During a match this forfeits the game.
  """
  @spec leave_room(String.t(), String.t()) :: {:ok, Server.snapshot()} | {:error, atom()}
  def leave_room(room_id, player_id) when is_binary(room_id) and is_binary(player_id) do
    with {:ok, pid} <- fetch_room_pid(room_id) do
      safe_call(fn -> Server.leave(pid, player_id) end)
    end
  end

  @doc """
  Starts the match before the room is full. Only the host can do this.
  """
  @spec start_game(String.t(), String.t()) :: {:ok, Server.snapshot()} | {:error, atom()}
  def start_game(room_id, player_id) when is_binary(room_id) and is_binary(player_id) do
    with {:ok, pid} <- fetch_room_pid(room_id) do
      safe_call(fn -> Server.start_game(pid, player_id) end)
    end
  end

  @doc """
  Fills a seat with a bot. Only the host can do this, and not during a match.

  The match starts right away if this fills the last seat.
  """
  @spec add_bot(String.t(), String.t()) :: {:ok, Server.snapshot()} | {:error, atom()}
  def add_bot(room_id, host_id) when is_binary(room_id) and is_binary(host_id) do
    with {:ok, pid} <- fetch_room_pid(room_id) do
      safe_call(fn -> Server.add_bot(pid, host_id) end)
    end
  end

  @doc """
  Removes a bot. Only the host can do this, and not during a match.
  """
  @spec remove_bot(String.t(), String.t(), String.t()) ::
          {:ok, Server.snapshot()} | {:error, atom()}
  def remove_bot(room_id, host_id, bot_id)
      when is_binary(room_id) and is_binary(host_id) and is_binary(bot_id) do
    with {:ok, pid} <- fetch_room_pid(room_id) do
      safe_call(fn -> Server.remove_bot(pid, host_id, bot_id) end)
    end
  end

  @doc """
  Executes a game action for a player in the given room.

  With `substitute: true`, which bots use when standing in for a disconnected player, the
  action is only accepted while that player is still away.
  """
  @spec perform_action(String.t(), String.t(), term(), keyword()) ::
          {:ok, Server.snapshot()} | {:error, atom() | String.t()}
  def perform_action(room_id, player_id, action, opts \\ [])
      when is_binary(room_id) and is_binary(player_id) do
    with {:ok, pid} <- fetch_room_pid(room_id) do
      safe_call(fn -> Server.perform_action(pid, player_id, action, opts) end)
    end
  end

  @doc """
  Resets a room for a rematch with the current players.

  Only a player seated in the room can request it.
  """
  @spec reset_room(String.t(), String.t()) :: {:ok, Server.snapshot()} | {:error, atom()}
  def reset_room(room_id, player_id) when is_binary(room_id) and is_binary(player_id) do
    with {:ok, pid} <- fetch_room_pid(room_id) do
      safe_call(fn -> Server.reset(pid, player_id) end)
    end
  end

  @doc """
  Fetches the current state snapshot of a room.
  """
  @spec get_room_state(String.t()) :: {:ok, Server.snapshot()} | {:error, atom()}
  def get_room_state(room_id) when is_binary(room_id) do
    with {:ok, pid} <- fetch_room_pid(room_id) do
      safe_call(fn -> {:ok, Server.get_state(pid)} end)
    end
  end

  @doc """
  Returns snapshots of all active rooms, sorted newest first.
  """
  @spec list_rooms() :: [Server.snapshot()]
  def list_rooms do
    RoomRegistry.list_rooms()
    |> Enum.reduce([], fn {_room_id, pid}, acc ->
      case safe_call(fn -> {:ok, Server.get_state(pid)} end) do
        {:ok, snapshot} -> [snapshot | acc]
        {:error, _} -> acc
      end
    end)
    |> Enum.sort_by(& &1.created_at, {:desc, DateTime})
  end

  @doc """
  Stops an active room process (useful for cleanup and testing).
  """
  @spec close_room(String.t()) :: :ok | {:error, :room_not_found}
  def close_room(room_id) when is_binary(room_id) do
    with {:ok, pid} <- fetch_room_pid(room_id) do
      RoomSupervisor.stop_room(pid)
      Store.delete(room_id)
      Phoenix.PubSub.broadcast(@pubsub, Server.room_topic(room_id), {:room_closed, room_id})
      Phoenix.PubSub.broadcast(@pubsub, Server.lobby_topic(), {:room_closed, room_id})
      :ok
    end
  end

  @doc """
  Subscribes the calling process to updates for a specific room.
  """
  @spec subscribe_room(String.t()) :: :ok | {:error, term()}
  def subscribe_room(room_id) when is_binary(room_id) do
    Phoenix.PubSub.subscribe(@pubsub, Server.room_topic(room_id))
  end

  @doc """
  Subscribes the calling process to lobby-wide room updates.
  """
  @spec subscribe_lobby() :: :ok | {:error, term()}
  def subscribe_lobby do
    Phoenix.PubSub.subscribe(@pubsub, Server.lobby_topic())
  end

  @doc """
  Generates a short URL-safe room ID.
  """
  @spec generate_room_id() :: String.t()
  def generate_room_id do
    for _ <- 1..6, into: "" do
      <<Enum.random(@id_alphabet)>>
    end
  end

  # Private helpers

  defp check_room_capacity do
    case max_rooms() do
      :infinity ->
        :ok

      limit when is_integer(limit) and limit >= 0 ->
        if RoomSupervisor.count_rooms() >= limit do
          {:error, :max_rooms_reached}
        else
          :ok
        end
    end
  end

  defp check_owner_capacity(nil), do: :ok

  defp check_owner_capacity(owner) do
    if OwnerRegistry.count(owner) >= max_rooms_per_owner() do
      {:error, :max_rooms_per_owner_reached}
    else
      :ok
    end
  end

  defp maybe_opt(opts, key) do
    if Keyword.has_key?(opts, key) do
      [{key, Keyword.fetch!(opts, key)}]
    else
      []
    end
  end

  defp resolve_game_module(opts) do
    cond do
      Keyword.has_key?(opts, :game_module) ->
        {:ok, Keyword.fetch!(opts, :game_module)}

      Keyword.has_key?(opts, :game_id) ->
        Games.fetch_module(Keyword.fetch!(opts, :game_id))

      true ->
        {:ok, Games.default_game()}
    end
  end

  defp fetch_room_pid(room_id) do
    case RoomRegistry.lookup(room_id) do
      {:ok, pid} -> {:ok, pid}
      :error -> {:error, :room_not_found}
    end
  end

  defp safe_call(fun) do
    fun.()
  catch
    :exit, {:noproc, _} -> {:error, :room_not_found}
    :exit, {:normal, _} -> {:error, :room_not_found}
    :exit, {:shutdown, _} -> {:error, :room_not_found}
    # The room crashed or did not answer in time; do not take the caller down with it
    :exit, _ -> {:error, :room_unavailable}
  end
end
