defmodule Caissa.Room.Registry do
  @moduledoc """
  Unique Registry mapping `room_id` strings to `Caissa.Room.Server` PIDs.

  Every room also keeps its latest snapshot here, so listing rooms does not wait for them.
  """

  @registry __MODULE__

  @doc """
  Child spec for starting the unique room registry under `Caissa.Supervisor`.
  """
  def child_spec(_opts) do
    Registry.child_spec(keys: :unique, name: @registry)
  end

  @doc """
  Returns the `{:via, Registry, ...}` tuple used to register and address a room process.
  """
  @spec via_tuple(String.t()) :: {:via, Registry, {module(), String.t()}}
  def via_tuple(room_id) when is_binary(room_id) do
    {:via, Registry, {@registry, room_id}}
  end

  @doc """
  Looks up the PID of a room by its `room_id`.
  """
  @spec lookup(String.t()) :: {:ok, pid()} | :error
  def lookup(room_id) when is_binary(room_id) do
    case Registry.lookup(@registry, room_id) do
      [{pid, _value}] -> {:ok, pid}
      [] -> :error
    end
  end

  @doc """
  Stores the latest snapshot of the calling room process.
  """
  @spec put_snapshot(map()) :: :ok
  def put_snapshot(%{room_id: room_id} = snapshot) do
    {_new, _old} = Registry.update_value(@registry, room_id, fn _old -> snapshot end)
    :ok
  end

  @doc """
  Returns the latest snapshots of all running rooms.
  """
  @spec list_snapshots() :: [map()]
  def list_snapshots do
    # A room is registered shortly before it has a snapshot, and shortly after it has ended
    for {pid, snapshot} <-
          Registry.select(@registry, [{{:_, :"$1", :"$2"}, [], [{{:"$1", :"$2"}}]}]),
        snapshot != nil and Process.alive?(pid),
        do: snapshot
  end
end
