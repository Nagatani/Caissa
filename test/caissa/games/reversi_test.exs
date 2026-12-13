defmodule Caissa.Games.ReversiTest do
  use ExUnit.Case, async: true

  alias Caissa.Games.Reversi

  @p1 "black-player"
  @p2 "white-player"

  defp new_game do
    Reversi.init_state(%{players: [@p1, @p2]})
  end

  test "initializes standard 8x8 Reversi board with 4 center discs and 4 legal moves for black" do
    state = new_game()

    assert state.board[27] == :white
    assert state.board[28] == :black
    assert state.board[35] == :black
    assert state.board[36] == :white
    assert state.scores == %{black: 2, white: 2}
    assert state.current_turn == @p1
    assert state.current_mark == :black
    assert Enum.sort(state.valid_moves) == [19, 26, 37, 44]
    assert Reversi.check_status(state) == :ongoing
  end

  test "flips opponent discs and alternates turns on valid move" do
    state = new_game()

    # Black plays pos 19 (row 2, col 3), flipping pos 27 (white) -> black
    assert {:ok, state} = Reversi.handle_action(state, @p1, {:place, 19})
    assert state.board[19] == :black
    assert state.board[27] == :black
    assert state.last_flipped == [27]
    assert state.scores == %{black: 4, white: 1}
    assert state.current_turn == @p2
    assert state.current_mark == :white
  end

  test "rejects out-of-turn, occupied, and non-flanking moves" do
    state = new_game()

    assert {:error, :not_your_turn} = Reversi.handle_action(state, @p2, {:place, 19})
    assert {:error, :cell_already_taken} = Reversi.handle_action(state, @p1, {:place, 27})
    assert {:error, :illegal_move} = Reversi.handle_action(state, @p1, {:place, 0})
    assert {:error, :invalid_position} = Reversi.handle_action(state, @p1, {:place, 64})
  end

  test "automatically passes when opponent has no legal moves, then wins on wipeout" do
    empty_board = Map.new(0..63, fn p -> {p, nil} end)

    # Row 0: B(0) W(1) _(2)
    # Row 7: B(56) W(57) _(58)
    # Black plays 2 (flips 1). White at 57 has Black on the edge (56), so White has 0 legal moves!
    # Turn passes back to Black, who can play 58 to win by wipeout.
    board =
      empty_board
      |> Map.put(0, :black)
      |> Map.put(1, :white)
      |> Map.put(56, :black)
      |> Map.put(57, :white)

    state = %{
      new_game()
      | board: board,
        scores: %{black: 2, white: 2},
        valid_moves: [2, 58]
    }

    assert {:ok, after_pass} = Reversi.handle_action(state, @p1, {:place, 2})
    assert after_pass.passed_mark == :white
    assert after_pass.current_turn == @p1
    assert after_pass.current_mark == :black
    assert after_pass.valid_moves == [58]
    assert Reversi.check_status(after_pass) == :ongoing

    assert {:ok, finished} = Reversi.handle_action(after_pass, @p1, {:place, 58})
    assert finished.scores == %{black: 6, white: 0}
    assert Reversi.check_status(finished) == {:winner, @p1}
    assert finished.current_turn == nil
  end

  test "serializes state and parses JSON actions cleanly" do
    state = new_game()
    serialized = Reversi.serialize_state(state)

    assert length(serialized.board) == 64
    assert Enum.at(serialized.board, 27) == "white"
    assert Enum.at(serialized.board, 28) == "black"
    assert serialized.current_mark == "black"

    assert {:ok, {:place, 19}} = Reversi.parse_action(%{"type" => "place", "position" => 19})
    assert {:error, :invalid_action} = Reversi.parse_action(%{"type" => "pass"})
  end
end
