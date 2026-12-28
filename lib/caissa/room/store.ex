defmodule Caissa.Room.Store do
  @moduledoc """
  Keeps a copy of every room on disk, so matches go on after the server restarts.

  Off unless `config :caissa, :rooms_dir` names a directory. Each room writes one file after
  every change and removes it when it closes. `restore_all/0` starts the rooms again when the
  application boots.

  A copy is dropped instead of restored when:

    * it is older than the idle timeout of the room
    * the code of the game has changed since, as its state may no longer fit the rules
    * it cannot be read

  The files hold player names and hidden information such as the cards of a hand. Nothing else
  may write to the directory: reading a file trusts its content.
  """

  require Logger

  alias Caissa.Room.Supervisor, as: RoomSupervisor

  @version 1
  @extension ".room"

  @doc """
  The configured directory, or `nil` when rooms are only kept in memory.
  """
  @spec dir() :: String.t() | nil
  def dir, do: Application.get_env(:caissa, :rooms_dir)

  @doc """
  Saves a room. A failure is logged, and the match goes on.
  """
  @spec save(String.t(), module(), map()) :: :ok
  def save(room_id, game_module, room) do
    if dir = dir() do
      saved = %{
        version: @version,
        room_id: room_id,
        game_module: game_module,
        game_code: game_module.module_info(:md5),
        saved_at: DateTime.utc_now(),
        room: room
      }

      path = path(dir, room_id)
      temporary = path <> ".tmp"

      # Renaming replaces the file at once, so a crash never leaves half a room behind
      with :ok <- File.write(temporary, :erlang.term_to_binary(saved)),
           :ok <- File.rename(temporary, path) do
        :ok
      else
        {:error, reason} ->
          Logger.error("could not save room #{room_id} in #{dir}: #{:file.format_error(reason)}")
      end
    end

    :ok
  end

  @doc """
  Removes the copy of a closed room.
  """
  @spec delete(String.t()) :: :ok
  def delete(room_id) do
    if dir = dir(), do: File.rm(path(dir, room_id))
    :ok
  end

  @doc """
  Starts the saved rooms and returns their number.
  """
  @spec restore_all() :: non_neg_integer()
  def restore_all do
    case dir() do
      nil -> 0
      dir -> restore_all(dir)
    end
  end

  defp restore_all(dir) do
    with :ok <- File.mkdir_p(dir),
         # Only for the user running the server
         :ok <- File.chmod(dir, 0o700),
         {:ok, names} <- File.ls(dir) do
      count =
        names
        |> Enum.filter(&(Path.extname(&1) == @extension))
        |> Enum.count(&restore(Path.join(dir, &1)))

      if count > 0, do: Logger.info("restored #{count} rooms from #{dir}")
      count
    else
      {:error, reason} ->
        Logger.error("could not restore rooms from #{dir}: #{:file.format_error(reason)}")
        0
    end
  end

  defp restore(path) do
    with {:ok, saved} <- read(path),
         :ok <- check(saved),
         {:ok, _pid} <- RoomSupervisor.start_room(room_id: saved.room_id, restore: saved) do
      true
    else
      # Restoring twice must not remove the copy of a running room
      {:error, {:already_started, _pid}} ->
        false

      {:error, reason} ->
        Logger.warning("dropped the saved room #{Path.basename(path)}: #{inspect(reason)}")
        File.rm(path)
        false
    end
  end

  defp read(path) do
    with {:ok, binary} <- File.read(path) do
      case :erlang.binary_to_term(binary) do
        %{version: @version} = saved -> {:ok, saved}
        _other -> {:error, :unknown_version}
      end
    end
  rescue
    ArgumentError -> {:error, :unreadable}
  end

  defp check(%{game_module: game_module, room: room} = saved) do
    age_ms = DateTime.diff(DateTime.utc_now(), saved.saved_at, :millisecond)

    cond do
      # :infinity is greater than any number
      age_ms > room.idle_timeout_ms -> {:error, :expired}
      not Code.ensure_loaded?(game_module) -> {:error, :unknown_game}
      game_module.module_info(:md5) != saved.game_code -> {:error, :game_changed}
      true -> :ok
    end
  end

  # Room IDs may contain anything, also characters with a meaning in paths
  defp path(dir, room_id) do
    name = :crypto.hash(:sha256, room_id) |> Base.encode16(case: :lower)
    Path.join(dir, name <> @extension)
  end
end
