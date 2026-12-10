defmodule Caissa.Room.Registry do
  @moduledoc """
  Unique Registry mapping `room_id` strings to `Caissa.Room.Server` PIDs.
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
  Returns a list of all currently registered `{room_id, pid}` tuples.
  """
  @spec list_rooms() :: [{String.t(), pid()}]
  def list_rooms do
    Registry.select(@registry, [{{:"$1", :"$2", :_}, [], [{{:"$1", :"$2"}}]}])
  end
end
