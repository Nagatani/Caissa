defmodule Caissa.Room.StoreTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  alias Caissa.Games.ColorReversi
  alias Caissa.Games.NumberPick
  alias Caissa.Room.Manager
  alias Caissa.Room.Registry, as: RoomRegistry
  alias Caissa.Room.Store
  alias Caissa.Room.Supervisor, as: RoomSupervisor

  @moduletag :tmp_dir

  setup %{tmp_dir: dir} do
    put_env(:rooms_dir, dir)
    put_env(:bot_delay_ms, 0)
    :ok
  end

  defp put_env(key, value) do
    previous = Application.fetch_env(:caissa, key)
    Application.put_env(:caissa, key, value)

    on_exit(fn ->
      case previous do
        {:ok, value} -> Application.put_env(:caissa, key, value)
        :error -> Application.delete_env(:caissa, key)
      end
    end)
  end

  defp create_room(opts \\ []) do
    room_id = "../STORE-#{System.unique_integer([:positive])}"
    {:ok, ^room_id} = Manager.create_room([room_id: room_id] ++ opts)
    on_exit(fn -> Manager.close_room(room_id) end)
    room_id
  end

  defp start_connection do
    start_supervised!({Agent, fn -> nil end}, id: make_ref())
  end

  # Ends the room the way a stopping server does: without a chance to say goodbye
  defp stop_server(room_id) do
    {:ok, pid} = RoomRegistry.lookup(room_id)
    ref = Process.monitor(pid)
    :ok = RoomSupervisor.stop_room(pid)
    assert_receive {:DOWN, ^ref, :process, ^pid, _reason}
    # The registry hears of it separately
    _ = :sys.get_state(Module.concat(RoomRegistry, PIDPartition0))
    :ok
  end

  defp restart_server(room_id) do
    stop_server(room_id)
    Store.restore_all()
  end

  defp files(dir), do: File.ls!(dir)
  defp presences(room), do: Map.new(room.players, &{&1.id, &1.presence})

  defp wait_for(condition) do
    assert_receive {:room_updated, room}, 2_000
    if condition.(room), do: room, else: wait_for(condition)
  end

  test "a match goes on after a restart, once the players are back", %{tmp_dir: dir} do
    room_id = create_room()

    {:ok, _} =
      Manager.join_room(room_id, %{id: "a", name: "Alice"}, connection: start_connection())

    {:ok, _} = Manager.join_room(room_id, %{id: "b", name: "Bob"}, connection: start_connection())
    {:ok, before} = Manager.perform_action(room_id, "a", {:place, 4})
    assert [_one] = files(dir)

    assert restart_server(room_id) == 1

    {:ok, room} = Manager.get_room_state(room_id)
    assert room.status == :playing
    assert room.game_state == before.game_state
    assert room.created_at == before.created_at
    assert presences(room) == %{"a" => :disconnected, "b" => :disconnected}

    {:ok, _} = Manager.join_room(room_id, %{id: "b", name: ""}, connection: start_connection())
    assert {:ok, room} = Manager.perform_action(room_id, "b", {:place, 0})
    assert presences(room)["b"] == :connected
    assert Enum.map(room.players, & &1.name) == ["Alice", "Bob"]
  end

  test "players who do not come back lose their seat" do
    room_id = create_room(disconnect_timeout_ms: 20)
    Manager.subscribe_room(room_id)
    connection = start_connection()
    {:ok, _} = Manager.join_room(room_id, %{id: "a", name: "Alice"}, connection: connection)
    # Seated without a connection, like clients of the HTTP API
    {:ok, _} = Manager.join_room(room_id, %{id: "b", name: "Bob"})

    restart_server(room_id)

    room = wait_for(&(&1.status == :finished))
    assert room.game_result == {:winner, "b"}
  end

  test "bots play on" do
    room_id = create_room()
    {:ok, _} = Manager.join_room(room_id, %{id: "a", name: "Alice"})
    {:ok, _} = Manager.add_bot(room_id, "a")
    restart_server(room_id)

    Manager.subscribe_room(room_id)
    {:ok, _} = Manager.perform_action(room_id, "a", {:place, 4})
    room = wait_for(&("a" in Caissa.Games.active_players(&1)))
    assert Enum.count(Map.values(room.game_state.board), & &1) == 2
  end

  test "a bot keeps standing in for a player until they return" do
    room_id = create_room(game_module: ColorReversi, disconnect_timeout_ms: 20)
    Manager.subscribe_room(room_id)
    connection = start_connection()
    {:ok, _} = Manager.join_room(room_id, %{id: "a", name: "Alice"})
    {:ok, _} = Manager.join_room(room_id, %{id: "b", name: "Bob"}, connection: connection)
    {:ok, _} = Manager.start_game(room_id, "a")
    Agent.stop(connection)
    wait_for(&(presences(&1)["b"] == :substituted))

    restart_server(room_id)

    {:ok, room} = Manager.get_room_state(room_id)
    assert presences(room)["b"] == :substituted

    {:ok, room} = Manager.join_room(room_id, %{id: "b", name: ""}, connection: start_connection())
    assert presences(room)["b"] == :connected
  end

  test "a time limit goes on where it was", %{tmp_dir: dir} do
    room_id = create_room(game_module: NumberPick)
    for id <- ~w(a b c), do: {:ok, _} = Manager.join_room(room_id, %{id: id, name: id})
    {:ok, before} = Manager.start_game(room_id, "a")
    [{name, expires_at}] = Map.to_list(before.timers)
    stop_server(room_id)

    # The server was down for ten minutes
    edit(dir, fn saved ->
      timers = %{name => DateTime.add(expires_at, -600)}

      %{
        saved
        | saved_at: DateTime.add(saved.saved_at, -600),
          room: %{saved.room | timers: timers}
      }
    end)

    assert Store.restore_all() == 1
    {:ok, room} = Manager.get_room_state(room_id)
    assert room.status == :playing
    assert DateTime.diff(room.timers[name], expires_at, :second) in 0..5
  end

  test "closed rooms leave nothing behind", %{tmp_dir: dir} do
    closed = create_room()
    idle = create_room(idle_timeout_ms: 20)
    Manager.subscribe_room(idle)
    :ok = Manager.close_room(closed)
    assert_receive {:room_closed, ^idle}, 2_000
    assert files(dir) == []
  end

  test "drops rooms that are too old, broken, or whose game has changed", %{tmp_dir: dir} do
    changes = [
      &%{&1 | saved_at: DateTime.add(&1.saved_at, -1, :hour)},
      &%{&1 | game_code: "other"},
      &%{&1 | game_module: Caissa.Games.Gone},
      &%{&1 | version: 0},
      &%{&1 | room: Map.put(&1.room, :unknown, 1)}
    ]

    for change <- changes do
      room_id = create_room()
      stop_server(room_id)
      edit(dir, change)

      assert capture_log(fn -> assert Store.restore_all() == 0 end) =~ "dropped the saved room"
      assert {:error, :room_not_found} = Manager.get_room_state(room_id)
      assert files(dir) == []
    end

    File.write!(Path.join(dir, "half.room"), "not a room")
    assert capture_log(fn -> assert Store.restore_all() == 0 end) =~ "unreadable"
    assert files(dir) == []
  end

  test "a running room is not affected by restoring", %{tmp_dir: dir} do
    room_id = create_room()
    assert Store.restore_all() == 0
    assert {:ok, _room} = Manager.get_room_state(room_id)
    assert [_one] = files(dir)
  end

  test "a match goes on when it cannot be saved", %{tmp_dir: dir} do
    put_env(:rooms_dir, Path.join(dir, "missing"))

    log =
      capture_log(fn ->
        room_id = create_room()
        assert {:ok, _} = Manager.join_room(room_id, %{id: "a", name: "Alice"})
      end)

    assert log =~ "could not save room"
  end

  test "nothing is written without a directory", %{tmp_dir: dir} do
    put_env(:rooms_dir, nil)
    room_id = create_room()
    stop_server(room_id)
    assert Store.restore_all() == 0
    assert files(dir) == []
  end

  defp edit(dir, fun) do
    [name] = files(dir)
    path = Path.join(dir, name)
    saved = path |> File.read!() |> :erlang.binary_to_term()
    File.write!(path, :erlang.term_to_binary(fun.(saved)))
  end
end
