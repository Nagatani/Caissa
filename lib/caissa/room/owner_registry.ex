defmodule Caissa.Room.OwnerRegistry do
  @moduledoc """
  Duplicate-key registry of room processes by owner (e.g. the creator's IP).

  Entries disappear with the room process, so counts never need manual cleanup.
  """

  def child_spec(_opts), do: Registry.child_spec(keys: :duplicate, name: __MODULE__)

  @doc "Registers the calling room process under `owner`. No-op for `nil`."
  @spec register(term()) :: :ok
  def register(nil), do: :ok

  def register(owner) do
    {:ok, _pid} = Registry.register(__MODULE__, owner, nil)
    :ok
  end

  @doc "Returns the number of live rooms created by `owner`."
  @spec count(term()) :: non_neg_integer()
  def count(owner), do: length(Registry.lookup(__MODULE__, owner))
end
