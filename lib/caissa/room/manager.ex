defmodule Caissa.Room.Manager do
  @moduledoc """
  Public facade for creating, joining, querying, and interacting with game rooms.

  Encapsulates `Caissa.Room.Supervisor`, `Caissa.Room.Registry`, `Caissa.Room.Server`,
  and `Phoenix.PubSub` subscriptions for LiveViews and external callers.
  """

  alias Caissa.Games
  alias Caissa.Room.Registry, as: RoomRegistry
  alias Caissa.Room.Server
  alias Caissa.Room.Supervisor, as: RoomSupervisor

  @pubsub Caissa.PubSub
  @id_alphabet ~c"ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

  @doc """
  Creates a new game room process under `Caissa.Room.Supervisor`.

  ## Options
    * `:room_id` - Custom room ID (auto-generated 6-char ID if omitted)
    * `:game_module` - Module implementing `Caissa.Game.Behaviour` (defaults to `Caissa.Games.TicTacToe`)
    * `:game_id` - String game identifier resolved via `Caissa.Games.fetch_module/1`
    * `:creator` - Optional `%{id: id, name: name}` map to join immediately as Player 1
    * `:idle_timeout_ms` - Idle timeout in milliseconds (defaults to 30 minutes)
  """
  @spec create_room(keyword()) :: {:ok, String.t()} | {:error, term()}
  def create_room(opts \\ []) do
    with {:ok, game_module} <- resolve_game_module(opts) do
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
          if Keyword.has_key?(opts, :idle_timeout_ms) do
            [idle_timeout_ms: Keyword.fetch!(opts, :idle_timeout_ms)]
          else
            []
          end

      case RoomSupervisor.start_room(server_opts) do
        {:ok, _pid} -> {:ok, room_id}
        {:error, {:already_started, _pid}} -> {:error, :room_already_exists}
        {:error, reason} -> {:error, reason}
      end
    end
  end

  @doc """
  Joins a player to an existing room.
  """
  @spec join_room(String.t(), %{id: String.t(), name: String.t()}) ::
          {:ok, Server.snapshot()} | {:error, atom()}
  def join_room(room_id, %{id: _id, name: _name} = player) when is_binary(room_id) do
    with {:ok, pid} <- fetch_room_pid(room_id) do
      safe_call(fn -> Server.join(pid, player) end)
    end
  end

  @doc """
  Executes a game action for a player in the given room.
  """
  @spec perform_action(String.t(), String.t(), term()) ::
          {:ok, Server.snapshot()} | {:error, atom() | String.t()}
  def perform_action(room_id, player_id, action)
      when is_binary(room_id) and is_binary(player_id) do
    with {:ok, pid} <- fetch_room_pid(room_id) do
      safe_call(fn -> Server.perform_action(pid, player_id, action) end)
    end
  end

  @doc """
  Resets a room for a rematch with the current players.
  """
  @spec reset_room(String.t()) :: {:ok, Server.snapshot()} | {:error, atom()}
  def reset_room(room_id) when is_binary(room_id) do
    with {:ok, pid} <- fetch_room_pid(room_id) do
      safe_call(fn -> Server.reset(pid) end)
    end
  end

  @doc """
  Fetches the current state snapshot of a room.
  """
  @spec get_room_state(String.t()) :: {:ok, Server.snapshot()} | {:error, :room_not_found}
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
  end
end
