defmodule Caissa.Room.RoomTest do
  use ExUnit.Case, async: false

  alias Caissa.Games.TicTacToe
  alias Caissa.Room.Manager
  alias Caissa.Room.Registry, as: RoomRegistry

  defp unique_room_id(prefix) do
    "#{prefix}-#{System.unique_integer([:positive])}"
  end

  defp cleanup_room(room_id) do
    on_exit(fn ->
      Manager.close_room(room_id)
    end)
  end

  defp timeout_ref(room_id) do
    {:ok, pid} = RoomRegistry.lookup(room_id)
    :sys.get_state(pid).timeout_ref
  end

  defp remaining_timeout(room_id), do: :erlang.read_timer(timeout_ref(room_id))

  describe "room lifecycle and player management" do
    test "creates a room, joins players, starts game, and rejects overflow players" do
      room_id = unique_room_id("LIFE")
      cleanup_room(room_id)

      assert {:ok, ^room_id} =
               Manager.create_room(
                 room_id: room_id,
                 game_module: TicTacToe,
                 creator: %{id: "p1", name: "Alice"}
               )

      assert {:ok, pid} = RoomRegistry.lookup(room_id)
      assert is_pid(pid)

      assert {:ok, state} = Manager.get_room_state(room_id)
      assert state.room_id == room_id
      assert state.status == :waiting
      assert length(state.players) == 1
      assert Enum.at(state.players, 0).name == "Alice"

      # Cannot act before game starts
      assert {:error, :game_not_started} = Manager.perform_action(room_id, "p1", {:place, 0})

      # Second player joins -> game starts automatically
      assert {:ok, state} = Manager.join_room(room_id, %{id: "p2", name: "Bob"})
      assert state.status == :playing
      assert state.game_result == :ongoing
      assert Enum.map(state.players, & &1.role) == [:x, :o]

      # Idempotent rejoin preserves player slot
      assert {:ok, state} = Manager.join_room(room_id, %{id: "p1", name: "Alice"})
      assert length(state.players) == 2

      # Third player is rejected with :room_full
      assert {:error, :room_full} = Manager.join_room(room_id, %{id: "p3", name: "Charlie"})
    end

    test "returns :room_not_found for nonexistent rooms" do
      assert {:error, :room_not_found} = Manager.get_room_state("DOES-NOT-EXIST")

      assert {:error, :room_not_found} =
               Manager.join_room("DOES-NOT-EXIST", %{id: "p1", name: "A"})

      assert {:error, :room_not_found} =
               Manager.perform_action("DOES-NOT-EXIST", "p1", {:place, 0})
    end
  end

  describe "PubSub broadcasting, gameplay, and rematch" do
    test "broadcasts state updates on room and lobby topics through full match and reset" do
      room_id = unique_room_id("PUBSUB")
      cleanup_room(room_id)

      assert :ok = Manager.subscribe_lobby()
      assert :ok = Manager.subscribe_room(room_id)

      assert {:ok, ^room_id} =
               Manager.create_room(
                 room_id: room_id,
                 creator: %{id: "p1", name: "Alice"}
               )

      assert_receive {:room_updated, %{room_id: ^room_id, status: :waiting}}

      assert {:ok, _} = Manager.join_room(room_id, %{id: "p2", name: "Bob"})
      # Both room topic and lobby topic receive the update
      assert_receive {:room_updated, %{room_id: ^room_id, status: :playing}}
      assert_receive {:room_updated, %{room_id: ^room_id, status: :playing}}

      # Play a winning sequence for p1: 0, 1, 2
      moves = [{"p1", 0}, {"p2", 3}, {"p1", 1}, {"p2", 4}, {"p1", 2}]

      for {player_id, pos} <- moves do
        assert {:ok, _} = Manager.perform_action(room_id, player_id, {:place, pos})
        assert_receive {:room_updated, %{room_id: ^room_id}}
      end

      assert {:ok, final_state} = Manager.get_room_state(room_id)
      assert final_state.status == :finished
      assert final_state.game_result == {:winner, "p1"}

      # Reset for rematch
      assert {:ok, reset_state} = Manager.reset_room(room_id, "p1")
      assert reset_state.status == :playing
      assert reset_state.game_result == :ongoing
      assert reset_state.game_state.move_count == 0
      assert_receive {:room_updated, %{room_id: ^room_id, status: :playing}}
    end
  end

  describe "idle timeout and memory reclamation" do
    test "automatically terminates normally after idle timeout and is not restarted" do
      room_id = unique_room_id("TIMEOUT")
      assert :ok = Manager.subscribe_room(room_id)

      assert {:ok, ^room_id} =
               Manager.create_room(
                 room_id: room_id,
                 idle_timeout_ms: 80
               )

      assert {:ok, pid} = RoomRegistry.lookup(room_id)
      ref = Process.monitor(pid)

      assert_receive {:room_closed, ^room_id}, 1_000
      assert_receive {:DOWN, ^ref, :process, ^pid, :normal}, 1_000

      # Verify transient restart did not respawn the room
      assert :error = RoomRegistry.lookup(room_id)
      assert {:error, :room_not_found} = Manager.get_room_state(room_id)
    end

    test "reclaims empty rooms faster using empty_timeout_ms" do
      room_id = unique_room_id("EMPTY")
      assert :ok = Manager.subscribe_room(room_id)

      assert {:ok, ^room_id} =
               Manager.create_room(
                 room_id: room_id,
                 idle_timeout_ms: 60_000,
                 empty_timeout_ms: 60
               )

      assert {:ok, pid} = RoomRegistry.lookup(room_id)
      ref = Process.monitor(pid)

      assert_receive {:room_closed, ^room_id}, 1_000
      assert_receive {:DOWN, ^ref, :process, ^pid, :normal}, 1_000
    end

    test "switches from empty_timeout_ms to idle_timeout_ms once the first player joins" do
      room_id = unique_room_id("FIRSTJOIN")
      cleanup_room(room_id)

      {:ok, ^room_id} =
        Manager.create_room(room_id: room_id, idle_timeout_ms: 60_000, empty_timeout_ms: 5_000)

      assert remaining_timeout(room_id) <= 5_000
      {:ok, _} = Manager.join_room(room_id, %{id: "p1", name: "Alice"})
      assert remaining_timeout(room_id) > 5_000
    end

    test "rejected joins and actions do not extend the idle timeout" do
      room_id = unique_room_id("REJECTED")
      cleanup_room(room_id)
      {:ok, ^room_id} = Manager.create_room(room_id: room_id, creator: %{id: "p1", name: "A"})
      {:ok, _} = Manager.join_room(room_id, %{id: "p2", name: "B"})
      timer = timeout_ref(room_id)

      assert {:error, :room_full} = Manager.join_room(room_id, %{id: "p3", name: "C"})
      assert {:error, :not_your_turn} = Manager.perform_action(room_id, "p2", {:place, 0})
      assert timeout_ref(room_id) == timer

      assert {:ok, _} = Manager.perform_action(room_id, "p1", {:place, 0})
      assert timeout_ref(room_id) != timer
    end

    test "ignores a stale timeout message from a replaced timer" do
      room_id = unique_room_id("STALE")
      cleanup_room(room_id)
      {:ok, ^room_id} = Manager.create_room(room_id: room_id)
      {:ok, pid} = RoomRegistry.lookup(room_id)
      stale = timeout_ref(room_id)
      {:ok, _} = Manager.join_room(room_id, %{id: "p1", name: "Alice"})

      send(pid, {:timeout, stale, :idle_timeout})
      assert {:ok, %{status: :waiting}} = Manager.get_room_state(room_id)
    end

    test "enforces max_rooms limit to prevent resource exhaustion" do
      original_max = Application.get_env(:caissa, :max_rooms)
      on_exit(fn -> Application.put_env(:caissa, :max_rooms, original_max) end)

      current = Caissa.Room.Supervisor.count_rooms()
      Application.put_env(:caissa, :max_rooms, current + 1)

      room_id = unique_room_id("CAP1")
      cleanup_room(room_id)
      assert {:ok, ^room_id} = Manager.create_room(room_id: room_id)

      assert {:error, :max_rooms_reached} =
               Manager.create_room(room_id: unique_room_id("CAP2"))
    end

    test "rejects reset_room while game is still ongoing" do
      room_id = unique_room_id("NORESET")
      cleanup_room(room_id)

      {:ok, ^room_id} = Manager.create_room(room_id: room_id, creator: %{id: "p1", name: "A"})
      {:ok, _} = Manager.join_room(room_id, %{id: "p2", name: "B"})

      assert {:error, :game_not_finished} = Manager.reset_room(room_id, "p1")
    end
  end

  describe "concurrent multi-room isolation" do
    test "runs 20 independent room processes concurrently without interference" do
      room_ids = Enum.map(1..20, fn i -> unique_room_id("CONC-#{i}") end)
      Enum.each(room_ids, &cleanup_room/1)

      results =
        room_ids
        |> Task.async_stream(
          fn room_id ->
            p1 = "#{room_id}-p1"
            p2 = "#{room_id}-p2"

            {:ok, ^room_id} =
              Manager.create_room(room_id: room_id, creator: %{id: p1, name: "P1"})

            {:ok, _} = Manager.join_room(room_id, %{id: p2, name: "P2"})

            # Play a complete winning game for p1 in this isolated room process
            {:ok, _} = Manager.perform_action(room_id, p1, {:place, 0})
            {:ok, _} = Manager.perform_action(room_id, p2, {:place, 3})
            {:ok, _} = Manager.perform_action(room_id, p1, {:place, 1})
            {:ok, _} = Manager.perform_action(room_id, p2, {:place, 4})
            {:ok, final} = Manager.perform_action(room_id, p1, {:place, 2})

            {room_id, final.status, final.game_result}
          end,
          max_concurrency: 20,
          timeout: :infinity
        )
        |> Enum.map(fn {:ok, res} -> res end)

      assert length(results) == 20

      for {room_id, status, game_result} <- results do
        expected_winner = "#{room_id}-p1"
        assert status == :finished
        assert game_result == {:winner, expected_winner}
      end

      # All 20 rooms should appear in list_rooms/0
      listed_ids = Manager.list_rooms() |> Enum.map(& &1.room_id) |> MapSet.new()
      assert Enum.all?(room_ids, &MapSet.member?(listed_ids, &1))
    end
  end
end
