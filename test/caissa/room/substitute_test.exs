defmodule Caissa.Room.SubstituteTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  alias Caissa.Games
  alias Caissa.Room.Manager
  alias Caissa.Support.SubstituteGame

  # Seats "a" and "b", then closes b's connection
  setup context do
    {:ok, room_id} =
      Manager.create_room(
        game_module: Map.get(context, :game, SubstituteGame),
        disconnect_timeout_ms: 20
      )

    on_exit(fn -> Manager.close_room(room_id) end)
    connection = start_supervised!({Agent, fn -> nil end})

    {:ok, _room} = Manager.join_room(room_id, %{id: "a", name: "A"}, connection: self())
    {:ok, _room} = Manager.join_room(room_id, %{id: "b", name: "B"}, connection: connection)
    {:ok, _room} = Manager.start_game(room_id, "a") |> started(room_id)
    :ok = Manager.subscribe_room(room_id)
    stop_supervised!(Agent)
    %{room_id: room_id}
  end

  # Two-player games start by themselves
  defp started({:error, :game_already_started}, room_id), do: Manager.get_room_state(room_id)
  defp started(result, _room_id), do: result

  defp presence(room, id), do: Enum.find(room.players, &(&1.id == id)).presence

  defp await_substitute do
    assert_receive {:room_updated, %{players: [_, %{id: "b", presence: :substituted}]} = room},
                   1_000

    room
  end

  test "a bot plays for a disconnected player", %{room_id: room_id} do
    assert %{status: :playing} = await_substitute()
    {:ok, _room} = Manager.perform_action(room_id, "a", :step)
    assert_receive {:room_updated, %{game_state: %{moves: ["b", "a"], current_turn: "a"}}}, 1_000
  end

  test "the seat is handed back when the player returns", %{room_id: room_id} do
    await_substitute()

    {:ok, room} = Manager.join_room(room_id, %{id: "b", name: ""}, connection: self())
    assert presence(room, "b") == :connected

    assert {:error, :seat_taken_back} =
             Manager.perform_action(room_id, "b", :step, substitute: true)

    # The bot is gone, so b's turn waits for b
    {:ok, _room} = Manager.perform_action(room_id, "a", :step)
    refute_receive {:room_updated, %{game_state: %{current_turn: "a", moves: ["b" | _]}}}, 100
    assert {:ok, room} = Manager.perform_action(room_id, "b", :step)
    assert presence(room, "b") == :connected
  end

  test "leaving on purpose still forfeits", %{room_id: room_id} do
    await_substitute()
    {:ok, _room} = Manager.join_room(room_id, %{id: "b", name: ""}, connection: self())

    assert {:ok, %{status: :finished, game_result: {:winner, "a"}}} =
             Manager.leave_room(room_id, "b")
  end

  test "a substituted player does not host, and is not in the rematch", %{room_id: room_id} do
    await_substitute()
    {:ok, room} = Manager.perform_action(room_id, "a", :win)
    assert presence(room, "b") == :left
    assert room.host_id == "a"
    assert {:error, :not_enough_players} = Manager.reset_room(room_id, "a")

    assert {:ok, %{players: [_, %{id: "b", presence: :connected}]}} =
             Manager.join_room(room_id, %{id: "b", name: "B"})
  end

  test "a broken substitute forfeits instead of hanging the match", %{room_id: room_id} do
    capture_log(fn ->
      {:ok, _room} = Manager.perform_action(room_id, "a", :break_bot)
      {:ok, _room} = Manager.perform_action(room_id, "a", :step)

      assert_receive {:room_updated, %{status: :finished, game_result: {:winner, "a"}}}, 1_000
    end)
  end

  @tag game: Caissa.Games.TicTacToe
  test "games without the callback forfeit, even if they support bots" do
    assert_receive {:room_updated, %{status: :finished, game_result: {:winner, "a"}}}, 1_000
  end

  test "bundled games choose their policy" do
    assert Games.disconnect_policy(Games.ColorReversi) == :bot
    assert Games.disconnect_policy(Games.NumberPick) == :bot
    assert Games.disconnect_policy(Games.Chess) == :forfeit
  end
end
