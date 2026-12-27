defmodule Caissa.Room.MultiplayerTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  alias Caissa.Room.Manager
  alias Caissa.Room.Registry, as: RoomRegistry
  alias Caissa.Support.{MultiGame, ThreePlayerGame}

  defp create_room(opts \\ []) do
    {:ok, room_id} = Manager.create_room(Keyword.merge([game_module: MultiGame], opts))
    on_exit(fn -> Manager.close_room(room_id) end)
    :ok = Manager.subscribe_room(room_id)
    room_id
  end

  defp join(room_id, player_id, opts \\ []) do
    Manager.join_room(room_id, %{id: player_id, name: player_id}, opts)
  end

  defp connection do
    start_supervised!({Agent, fn -> nil end}, id: make_ref(), restart: :temporary)
  end

  defp disconnect(pid) do
    ref = Process.monitor(pid)
    Process.exit(pid, :kill)
    assert_receive {:DOWN, ^ref, :process, ^pid, _}
  end

  defp presences(snapshot), do: Map.new(snapshot.players, &{&1.id, &1.presence})
  defp ids(snapshot), do: Enum.map(snapshot.players, & &1.id)

  describe "starting a match" do
    test "waits for the host at the minimum and includes everyone seated" do
      room_id = create_room()
      {:ok, room} = join(room_id, "a")
      refute room.can_start
      assert {:error, :not_enough_players} = Manager.start_game(room_id, "a")

      {:ok, _} = join(room_id, "b")
      {:ok, room} = join(room_id, "c")
      assert %{status: :waiting, can_start: true, host_id: "a"} = room

      assert {:error, :not_host} = Manager.start_game(room_id, "b")
      assert {:ok, room} = Manager.start_game(room_id, "a")
      assert room.status == :playing
      assert room.game_state.order == ["a", "b", "c"]
      assert {:error, :game_already_started} = Manager.start_game(room_id, "a")
    end

    test "starts automatically when full" do
      room_id = create_room()
      for id <- ~w(a b c), do: assert({:ok, %{status: :waiting}} = join(room_id, id))
      assert {:ok, %{status: :playing}} = join(room_id, "d")
    end

    test "turns newcomers away during a match but lets seated players back in" do
      room_id = create_room()
      for id <- ~w(a b), do: join(room_id, id)
      {:ok, _} = Manager.start_game(room_id, "a")

      assert {:error, :game_in_progress} = join(room_id, "late")
      assert {:error, :not_a_player} = Manager.perform_action(room_id, "late", :pass)
      assert {:ok, room} = join(room_id, "b")
      assert ids(room) == ["a", "b"]
    end

    test "a rematch includes players who joined after the previous match" do
      room_id = create_room()
      for id <- ~w(a b), do: join(room_id, id)
      {:ok, _} = Manager.start_game(room_id, "a")
      {:ok, %{status: :finished}} = Manager.perform_action(room_id, "a", :win)

      assert {:ok, %{status: :finished}} = join(room_id, "c")
      assert {:ok, room} = Manager.reset_room(room_id, "b")
      assert room.game_state.order == ["a", "b", "c"]
    end
  end

  describe "seats and connections" do
    test "a player who reconnects in time keeps their seat and name" do
      room_id = create_room(disconnect_timeout_ms: 200)
      pid = connection()
      {:ok, _} = join(room_id, "a", connection: pid)
      {:ok, _} = join(room_id, "b")

      disconnect(pid)
      assert_receive {:room_updated, %{players: [%{id: "a", presence: :disconnected}, _]}}

      {:ok, room} = Manager.join_room(room_id, %{id: "a", name: ""}, connection: connection())
      assert [%{id: "a", name: "a", presence: :connected}, _] = room.players

      # The pending expiry was cancelled
      refute_receive {:room_updated, %{players: [%{id: "b"}]}}, 350
    end

    test "a seat stays connected while another connection is open" do
      room_id = create_room()
      first = connection()
      {:ok, _} = join(room_id, "a", connection: first)
      {:ok, _} = join(room_id, "a", connection: connection())

      disconnect(first)
      {:ok, room} = Manager.get_room_state(room_id)
      assert presences(room) == %{"a" => :connected}
    end

    test "a waiting seat is freed after the grace period and hosting passes on" do
      room_id = create_room(disconnect_timeout_ms: 50)
      pid = connection()
      {:ok, _} = join(room_id, "a", connection: pid)
      {:ok, _} = join(room_id, "b")

      disconnect(pid)
      assert_receive {:room_updated, %{host_id: "b", players: [%{id: "b"}]}}, 1_000
    end

    test "the room closes early once everyone has gone" do
      room_id = create_room(disconnect_timeout_ms: 20, empty_timeout_ms: 50)
      pid = connection()
      {:ok, _} = join(room_id, "a", connection: pid)
      disconnect(pid)
      assert_receive {:room_closed, ^room_id}, 1_000
    end

    test "not reconnecting during a match forfeits it" do
      room_id = create_room(game_module: Caissa.Games.TicTacToe, disconnect_timeout_ms: 50)
      pid = connection()
      {:ok, _} = join(room_id, "a", connection: pid)
      {:ok, %{status: :playing}} = join(room_id, "b")
      disconnect(pid)

      assert_receive {:room_updated, %{status: :finished, game_result: {:winner, "b"}} = room},
                     1_000

      assert presences(room) == %{"a" => :left, "b" => :connected}

      # The seat is free again, so someone else can join for a rematch
      assert {:error, :not_enough_players} = Manager.reset_room(room_id, "b")
      {:ok, room} = join(room_id, "c")
      assert ids(room) == ["b", "c"]
      assert {:ok, %{status: :playing}} = Manager.reset_room(room_id, "c")
    end
  end

  describe "leaving a match" do
    test "the game continues when it implements handle_player_left/2" do
      room_id = create_room()
      for id <- ~w(a b c), do: join(room_id, id)
      {:ok, _} = Manager.start_game(room_id, "a")

      assert {:ok, room} = Manager.leave_room(room_id, "a")
      assert room.status == :playing
      assert room.game_state.order == ["b", "c"]
      assert {:error, :not_a_player} = Manager.perform_action(room_id, "a", :pass)
      assert {:error, :not_a_player} = Manager.leave_room(room_id, "a")
      assert {:error, :game_in_progress} = join(room_id, "a")

      assert {:ok, %{game_result: {:winner, "c"}}} = Manager.leave_room(room_id, "b")
    end

    test "is aborted without the callback when several players remain" do
      room_id = create_room(game_module: ThreePlayerGame)
      for id <- ~w(a b c), do: join(room_id, id)

      assert {:ok, %{status: :finished, game_result: :aborted}} =
               Manager.leave_room(room_id, "b")
    end
  end

  describe "failure isolation" do
    test "errors in game rules keep the match playable" do
      room_id = create_room()
      for id <- ~w(a b), do: join(room_id, id)
      {:ok, before} = Manager.start_game(room_id, "a")

      log =
        capture_log(fn ->
          for action <- [:crash, :exit, :invalid_return] do
            assert {:error, :game_error} = Manager.perform_action(room_id, "a", action)
          end
        end)

      assert log =~ "crash in game rules"
      assert Manager.get_room_state(room_id) == {:ok, before}
      assert {:ok, _} = Manager.perform_action(room_id, "a", :pass)
    end

    test "many crashing rooms do not affect other rooms or the supervisor" do
      bystander = create_room()
      supervisor = Process.whereis(Caissa.Room.Supervisor)

      capture_log(fn ->
        for _ <- 1..10 do
          room_id = create_room()
          {:ok, pid} = RoomRegistry.lookup(room_id)
          ref = Process.monitor(pid)
          Process.exit(pid, :kill)
          assert_receive {:DOWN, ^ref, :process, ^pid, :killed}
        end
      end)

      assert Process.whereis(Caissa.Room.Supervisor) == supervisor
      assert {:ok, _} = Manager.get_room_state(bystander)
    end

    test "a crashing room announces that it closed and callers get an error" do
      room_id = create_room()
      {:ok, pid} = RoomRegistry.lookup(room_id)

      capture_log(fn ->
        # Corrupt the state so the next request crashes the process itself
        :sys.replace_state(pid, fn {status, data} -> {status, %{data | players: nil}} end)
        assert {:error, :room_unavailable} = Manager.get_room_state(room_id)
        assert_receive {:room_closed, ^room_id}
      end)

      assert {:error, :room_not_found} = Manager.get_room_state(room_id)
    end
  end
end
