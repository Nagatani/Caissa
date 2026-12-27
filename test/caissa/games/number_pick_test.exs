defmodule Caissa.Games.NumberPickTest do
  use ExUnit.Case, async: true

  alias Caissa.Games.NumberPick, as: Game

  defp new(players \\ ~w(a b c)) do
    {:ok, state, [{:timer, :round, _ms}]} = Game.init_state(%{players: players})
    state
  end

  # Applies picks in order and returns the last result
  defp pick(state, picks) do
    Enum.reduce(picks, {:ok, state}, fn {player_id, number}, result ->
      Game.handle_action(elem(result, 1), player_id, {:pick, number})
    end)
  end

  test "reveals once everyone has picked, and only unique numbers score" do
    {:ok, state} = pick(new(), [{"a", 4}, {"b", 4}])
    assert state.phase == :picking
    assert Game.active_players(state) == ["c"]

    {:ok, state, effects} = Game.handle_action(state, "c", {:pick, 2})
    assert state.phase == :reveal
    assert state.scores == %{"a" => 0, "b" => 0, "c" => 2}
    assert Game.active_players(state) == []
    assert [{:cancel_timer, :round}, {:timer, :reveal, _}] = effects

    {:ok, state, [{:timer, :round, _}]} = Game.handle_timeout(state, :reveal)
    assert %{phase: :picking, round: 2, picks: picks} = state
    assert picks == %{}
  end

  test "running out of time reveals with nothing for those who did not pick" do
    {:ok, state} = pick(new(), [{"a", 3}])
    {:ok, state, _} = Game.handle_timeout(state, :round)
    assert state.gains == %{"a" => 3, "b" => 0, "c" => 0}
  end

  test "rejects invalid picks" do
    state = new()
    assert {:error, :invalid_number} = Game.handle_action(state, "a", {:pick, 0})
    assert {:error, :invalid_number} = Game.handle_action(state, "a", {:pick, 5})
    assert {:error, :invalid_action} = Game.handle_action(state, "a", :pass)
    assert {:error, :invalid_action} = Game.parse_action(%{"type" => "pick", "number" => "1"})

    {:ok, state} = pick(state, [{"a", 1}])
    assert {:error, :already_picked} = Game.handle_action(state, "a", {:pick, 2})

    {:ok, state, _} = Game.handle_timeout(state, :round)
    assert {:error, :round_closed} = Game.handle_action(state, "b", {:pick, 2})
  end

  test "hides other players' picks until they are revealed" do
    {:ok, state} = pick(new(), [{"a", 3}])
    assert Game.view_state(state, "a").picks == %{"a" => 3}
    assert Game.view_state(state, "b").picks == %{"a" => :hidden}
    assert Game.view_state(state, :spectator).picks == %{"a" => :hidden}

    {:ok, state, _} = Game.handle_timeout(state, :round)
    assert Game.view_state(state, :spectator).picks == %{"a" => 3}
  end

  test "a leaver no longer holds up the round and ranks last" do
    {:ok, state} = pick(new(), [{"a", 3}, {"b", 1}])
    {:ok, state, _} = Game.handle_player_left(state, "c")
    assert state.phase == :reveal
    assert state.gains == %{"a" => 3, "b" => 1}

    {:ok, state} = Game.handle_player_left(state, "a")
    assert Game.check_status(state) == {:finished, %{rankings: [["b"], ["a"], ["c"]]}}
  end

  test "ends after the last round with ties sharing a rank" do
    final =
      Enum.reduce(1..5, new(), fn round, state ->
        {:ok, state} = pick(state, [{"a", 4}, {"b", 1}])

        case Game.handle_action(state, "c", {:pick, 1}) do
          {:ok, state, _effects} ->
            assert Game.check_status(state) == :ongoing
            {:ok, state, _} = Game.handle_timeout(state, :reveal)
            state

          {:ok, state} ->
            assert round == 5
            state
        end
      end)

    assert final.scores["a"] == 20
    assert Game.check_status(final) == {:finished, %{rankings: [["a"], ["b", "c"]]}}
    assert {:ok, _json} = Jason.encode(Game.serialize_state(final))
  end
end
