defmodule Caissa.Room.ListTest do
  use ExUnit.Case, async: false

  alias Caissa.Room.Manager
  alias Caissa.Room.Registry, as: RoomRegistry

  setup do
    room_id = "LIST-#{System.unique_integer([:positive])}"
    {:ok, ^room_id} = Manager.create_room(room_id: room_id)
    on_exit(fn -> Manager.close_room(room_id) end)
    {:ok, room_id: room_id}
  end

  defp listed(room_id), do: Enum.find(Manager.list_rooms(), &(&1.room_id == room_id))

  test "shows the latest state of a room", %{room_id: room_id} do
    assert listed(room_id).players == []

    {:ok, _} = Manager.join_room(room_id, %{id: "a", name: "Alice"})
    {:ok, _} = Manager.join_room(room_id, %{id: "b", name: "Bob"})
    {:ok, room} = Manager.perform_action(room_id, "a", {:place, 4})
    assert listed(room_id) == room
    assert {:ok, ^room} = Manager.get_room_state(room_id)

    :ok = Manager.close_room(room_id)
    refute listed(room_id)
  end

  test "does not wait for a busy room", %{room_id: room_id} do
    {:ok, pid} = RoomRegistry.lookup(room_id)
    :ok = :sys.suspend(pid)
    assert listed(room_id)
    :ok = :sys.resume(pid)
  end
end
