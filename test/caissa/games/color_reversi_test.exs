defmodule Caissa.Games.ColorReversiTest do
  use ExUnit.Case, async: true

  alias Caissa.Games.ColorReversi, as: Game

  defp new(players) do
    {:ok, state, [{:timer, :turn, _ms}]} = Game.init_state(%{players: players})
    state
  end

  defp with_board(state, stones) do
    board = Map.new(0..63, &{&1, Map.get(stones, &1)})
    %{state | board: board, valid_moves: Game.legal_moves(board, state.current_mark)}
  end

  defp play_randomly(state) do
    case Game.check_status(state) do
      :ongoing ->
        move = Enum.random(state.valid_moves)
        {:ok, state, _effects} = Game.handle_action(state, state.current_turn, {:place, move})
        play_randomly(state)

      result ->
        {state, result}
    end
  end

  test "fills the centre with each colour and neutral stones" do
    assert Enum.frequencies(Map.values(new(~w(a b c d)).board)) ==
             %{nil => 60, red: 1, blue: 1, green: 1, yellow: 1}

    assert Enum.frequencies(Map.values(new(~w(a b c)).board))[:neutral] == 1
    assert Enum.frequencies(Map.values(new(~w(a b)).board))[:neutral] == 2
  end

  test "flips every colour enclosed in a line, and only then" do
    state = with_board(new(~w(a b c d)), %{0 => :red, 1 => :blue, 2 => :green, 9 => :blue})
    assert 3 in state.valid_moves

    {:ok, state, _} = Game.handle_action(state, "a", {:place, 3})
    assert Enum.sort(state.last_flipped) == [1, 2]
    assert state.board[1] == :red
    assert state.board[9] == :blue
    assert state.scores == %{red: 4, blue: 1, green: 0, yellow: 0}
    assert state.current_turn == "b"
  end

  test "lines do not wrap around the board edge" do
    state = with_board(new(~w(a b)), %{6 => :red, 7 => :blue})
    refute 8 in Game.legal_moves(state.board, :red)
    assert Game.legal_moves(state.board, :blue) == [5]
  end

  test "a player with no flips, or no stones, may place next to any stone" do
    state = with_board(new(~w(a b)), %{0 => :blue})
    assert Enum.sort(state.valid_moves) == [1, 8, 9]
  end

  test "rejects invalid moves" do
    state = new(~w(a b c))
    assert {:error, :not_your_turn} = Game.handle_action(state, "b", {:place, 0})
    assert {:error, :illegal_move} = Game.handle_action(state, "a", {:place, 0})
    assert {:error, :cell_already_taken} = Game.handle_action(state, "a", {:place, 27})
    assert {:error, :invalid_position} = Game.handle_action(state, "a", {:place, 64})
    assert {:error, :invalid_action} = Game.handle_action(state, "a", :pass)
    assert {:error, :invalid_action} = Game.parse_action(%{"type" => "place", "position" => "1"})
  end

  test "running out of time skips the turn" do
    {:ok, state, [{:timer, :turn, _}]} = Game.handle_timeout(new(~w(a b c)), :turn)
    assert state.current_turn == "b"
    assert state.skipped_player == "a"
    assert state.move_count == 0
  end

  test "a leaver is skipped, keeps their stones, and ranks last" do
    state = new(~w(a b c))
    {:ok, state, [{:timer, :turn, _}]} = Game.handle_player_left(state, "a")
    assert state.current_turn == "b"
    assert state.board[27] == :red

    {:ok, state, _} = Game.handle_timeout(state, :turn)
    {:ok, state, _} = Game.handle_timeout(state, :turn)
    assert state.current_turn == "b"

    {:ok, state} = Game.handle_player_left(state, "c")
    assert Game.check_status(state) == {:finished, %{rankings: [["b"], ["c"], ["a"]]}}
  end

  test "leaving out of turn does not change whose turn it is" do
    assert {:ok, %{current_turn: "a"} = state} = Game.handle_player_left(new(~w(a b c)), "b")
    {:ok, state, _} = Game.handle_timeout(state, :turn)
    assert state.current_turn == "c"
  end

  test "equal scores share a rank" do
    state = %{new(~w(a b c)) | finished?: true, scores: %{red: 10, blue: 20, green: 10}}
    assert Game.check_status(state) == {:finished, %{rankings: [["b"], ["a", "c"]]}}
  end

  test "random matches always finish with a full board and everyone ranked" do
    for count <- 2..4, _ <- 1..15 do
      players = Enum.take(~w(a b c d), count)
      {state, {:finished, %{rankings: rankings}}} = play_randomly(new(players))
      refute nil in Map.values(state.board)
      assert Enum.sort(List.flatten(rankings)) == players
      assert {:ok, _json} = Jason.encode(Game.serialize_state(state))
    end
  end
end
