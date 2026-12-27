defmodule Caissa.Room.BotTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  alias Caissa.Room.{BotSupervisor, Manager}
  alias Caissa.Support.{BrokenBotGame, MultiGame, SecretGame}

  defp create_room(opts) do
    {:ok, room_id} = Manager.create_room(opts)
    on_exit(fn -> Manager.close_room(room_id) end)
    :ok = Manager.subscribe_room(room_id)
    {:ok, _room} = Manager.join_room(room_id, %{id: "host", name: "Host"})
    room_id
  end

  defp bot_pid(player_id) do
    BotSupervisor
    |> DynamicSupervisor.which_children()
    |> Enum.find_value(fn {_id, pid, _type, _modules} ->
      if :sys.get_state(pid).player_id == player_id, do: pid
    end)
  end

  # Plays the host's turns with the game's own suggestions until the match ends
  defp play_to_end(room_id) do
    receive do
      {:room_updated, %{status: :finished} = room} ->
        room

      {:room_updated, %{status: :playing} = room} ->
        if "host" in Caissa.Games.active_players(room) do
          action = Enum.random(room.game_module.bot_actions(room.game_state, "host"))
          Manager.perform_action(room_id, "host", action)
        end

        play_to_end(room_id)

      {:room_updated, _room} ->
        play_to_end(room_id)
    after
      6_000 -> flunk("the match stopped")
    end
  end

  test "one human plays a full match against three bots, and a rematch" do
    room_id = create_room(game_id: "color_reversi")
    for _ <- 1..3, do: {:ok, _room} = Manager.add_bot(room_id, "host")

    room = play_to_end(room_id)
    assert Enum.map(room.players, & &1.name) == ["Host", "Bot 1", "Bot 2", "Bot 3"]
    assert {:finished, %{rankings: rankings}} = room.game_result
    assert length(List.flatten(rankings)) == 4

    {:ok, %{status: :playing}} = Manager.reset_room(room_id, "host")
    assert %{status: :finished} = play_to_end(room_id)
  end

  test "bots act at the same time as humans in simultaneous games" do
    room_id = create_room(game_id: "number_pick")
    for _ <- 1..2, do: {:ok, _room} = Manager.add_bot(room_id, "host")
    {:ok, _room} = Manager.start_game(room_id, "host")

    assert_receive {:room_updated, %{game_state: %{picks: picks}}} when map_size(picks) == 2
    refute Map.has_key?(picks, "host")
  end

  test "only the host changes bots, between matches, in games that support them" do
    room_id = create_room(game_id: "color_reversi")
    {:ok, _room} = Manager.join_room(room_id, %{id: "guest", name: "Guest"})
    assert {:error, :not_host} = Manager.add_bot(room_id, "guest")
    assert {:error, :not_host} = Manager.add_bot(room_id, "stranger")

    {:ok, %{players: [_, _, %{id: bot_id, bot?: true}]}} = Manager.add_bot(room_id, "host")
    assert {:error, :not_host} = Manager.remove_bot(room_id, "guest", bot_id)
    assert {:error, :not_a_bot} = Manager.remove_bot(room_id, "host", "guest")

    ref = Process.monitor(bot_pid(bot_id))
    assert {:ok, %{players: [_, _]}} = Manager.remove_bot(room_id, "host", bot_id)
    assert_receive {:DOWN, ^ref, :process, _pid, :normal}

    {:ok, _room} = Manager.start_game(room_id, "host")
    assert {:error, :game_in_progress} = Manager.add_bot(room_id, "host")

    unsupported = create_room(game_module: MultiGame)
    assert {:error, :bots_not_supported} = Manager.add_bot(unsupported, "host")

    assert {:error, :bots_not_supported} =
             Manager.add_bot(create_room(game_module: SecretGame), "host")
  end

  test "bots never host, and a room with only bots left closes" do
    room_id = create_room(game_id: "number_pick", empty_timeout_ms: 50)
    {:ok, %{players: [_, %{id: bot_id}]}} = Manager.add_bot(room_id, "host")
    ref = Process.monitor(bot_pid(bot_id))

    assert {:ok, %{host_id: nil}} = Manager.leave_room(room_id, "host")
    assert_receive {:room_closed, ^room_id}, 1_000
    assert_receive {:DOWN, ^ref, :process, _pid, :normal}
  end

  test "a broken bot forfeits instead of hanging the match" do
    room_id = create_room(game_module: BrokenBotGame, disconnect_timeout_ms: 20)

    capture_log(fn ->
      {:ok, %{status: :playing}} = Manager.add_bot(room_id, "host")

      assert_receive {:room_updated, %{status: :finished, game_result: {:winner, "host"}}},
                     1_000
    end)
  end
end
