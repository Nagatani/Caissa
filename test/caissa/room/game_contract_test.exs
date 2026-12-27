defmodule Caissa.Room.GameContractTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  alias Caissa.Games
  alias Caissa.Room.Manager
  alias Caissa.Support.SecretGame
  alias CaissaWeb.RoomSerializer

  setup do
    {:ok, room_id} = Manager.create_room(game_module: SecretGame)
    on_exit(fn -> Manager.close_room(room_id) end)
    for id <- ~w(a b c), do: {:ok, _} = Manager.join_room(room_id, %{id: id, name: id})
    :ok = Manager.subscribe_room(room_id)
    %{room_id: room_id}
  end

  defp act(room_id, player_id, action), do: Manager.perform_action(room_id, player_id, action)

  test "everyone can act at once and the result is a ranking with ties", %{room_id: room_id} do
    {:ok, room} = act(room_id, "c", {:pick, 5})
    assert Enum.sort(Games.active_players(room)) == ["a", "b"]
    {:ok, _} = act(room_id, "a", {:pick, 9})
    {:ok, room} = act(room_id, "b", {:pick, 5})

    assert %{status: :finished, timers: timers} = room
    assert timers == %{}
    assert room.game_result == {:finished, %{rankings: [["a"], ["b", "c"]]}}

    assert %{game_result: %{type: "ranking", rankings: [["a"], ["b", "c"]]}, active_players: []} =
             RoomSerializer.serialize_room(room)
  end

  test "a timer advances the match when players do not act", %{room_id: room_id} do
    {:ok, room} = act(room_id, "b", {:pick, 1})

    assert [%{name: "round", remaining_ms: remaining}] =
             RoomSerializer.serialize_room(room).timers

    assert remaining in 0..150

    assert_receive {:room_updated,
                    %{
                      status: :finished,
                      game_result: {:finished, %{rankings: [["b"], ["a", "c"]]}}
                    }},
                   1_000
  end

  test "timers can be replaced and cancelled", %{room_id: room_id} do
    {:ok, _} = act(room_id, "a", :extend)
    refute_receive {:room_updated, %{status: :finished}}, 250
    assert {:ok, %{timers: timers}} = act(room_id, "a", :cancel)
    assert timers == %{}
  end

  test "a crash in handle_timeout/2 aborts the match instead of hanging it", %{room_id: room_id} do
    capture_log(fn ->
      {:ok, _} = act(room_id, "a", :break)
      assert_receive {:room_updated, %{status: :finished, game_result: :aborted}}, 1_000
    end)
  end

  test "invalid effects are rejected without changing the match", %{room_id: room_id} do
    capture_log(fn -> assert {:error, :game_error} = act(room_id, "a", :bad_effect) end)
    assert {:ok, %{status: :playing}} = Manager.get_room_state(room_id)
  end

  test "each viewer only sees their own hidden information", %{room_id: room_id} do
    {:ok, _} = act(room_id, "a", :extend)
    {:ok, room} = act(room_id, "a", {:pick, 7})

    picks = fn viewer -> RoomSerializer.serialize_room(room, viewer).game_state.picks end
    assert picks.("a")["a"] == 7
    assert picks.("b")["a"] == :hidden
    assert RoomSerializer.serialize_room(room).game_state.picks["a"] == :hidden
  end
end
