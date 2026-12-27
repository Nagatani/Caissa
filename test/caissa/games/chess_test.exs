defmodule Caissa.Games.ChessTest do
  use ExUnit.Case, async: true

  alias Caissa.Games.Chess

  @white "white-player"
  @black "black-player"

  defp new_game do
    Chess.init_state(%{players: [@white, @black]})
  end

  defp sq(<<file, rank>>) when file in ?a..?h and rank in ?1..?8 do
    col = file - ?a
    row = 8 - (rank - ?0)
    row * 8 + col
  end

  defp play_moves(state, moves) do
    Enum.reduce(moves, state, fn {player, from, to}, acc ->
      {:ok, next} = Chess.handle_action(acc, player, {:move, sq(from), sq(to)})
      next
    end)
  end

  test "initializes standard 8x8 chess board with 20 opening legal moves for white" do
    state = new_game()

    assert state.board[sq("e1")] == {:white, :king}
    assert state.board[sq("d1")] == {:white, :queen}
    assert state.board[sq("e8")] == {:black, :king}
    assert state.board[sq("a2")] == {:white, :pawn}
    assert state.board[sq("h7")] == {:black, :pawn}
    assert state.current_turn == @white
    assert state.current_mark == :white
    assert not state.in_check?

    total_moves = state.legal_moves |> Map.values() |> Enum.map(&length/1) |> Enum.sum()
    assert total_moves == 20
    assert Chess.check_status(state) == :ongoing
  end

  test "detects Fool's Mate checkmate accurately" do
    state =
      play_moves(new_game(), [
        {@white, "f2", "f3"},
        {@black, "e7", "e5"},
        {@white, "g2", "g4"},
        {@black, "d8", "h4"}
      ])

    assert Chess.check_status(state) == {:winner, @black}
    assert state.end_reason == :checkmate
    assert state.in_check?
    assert state.current_turn == nil

    assert {:error, :game_already_finished} =
             Chess.handle_action(state, @white, {:move, sq("e2"), sq("e3")})
  end

  test "prevents illegal moves and moves that leave own king in check" do
    state = new_game()

    assert {:error, :not_your_turn} =
             Chess.handle_action(state, @black, {:move, sq("e7"), sq("e5")})

    assert {:error, :illegal_move} =
             Chess.handle_action(state, @white, {:move, sq("e2"), sq("e5")})

    # Pin test: 1. e4 e5 2. Qh5 -> Black f7 pawn cannot move if f7 were pinned, or after 1. e4 e5 2. Bb5:
    # Actually 1. e4 e5 2. Qh5 g6? 3. Qxe5+ puts black in check; black must respond to check.
    checked_state =
      play_moves(new_game(), [
        {@white, "e2", "e4"},
        {@black, "e7", "e5"},
        {@white, "d1", "h5"},
        {@black, "b8", "c6"},
        {@white, "h5", "e5"}
      ])

    assert checked_state.in_check?
    # Black cannot ignore check by moving a7 -> a6
    assert {:error, :illegal_move} =
             Chess.handle_action(checked_state, @black, {:move, sq("a7"), sq("a6")})

    # Black can capture the checking Queen with Nc6xe5
    assert {:ok, resolved} =
             Chess.handle_action(checked_state, @black, {:move, sq("c6"), sq("e5")})

    assert not resolved.in_check?
    assert :queen in resolved.captured.black
  end

  test "supports kingside castling when path is clear and not attacked" do
    state =
      play_moves(new_game(), [
        {@white, "e2", "e4"},
        {@black, "e7", "e5"},
        {@white, "g1", "f3"},
        {@black, "b8", "c6"},
        {@white, "f1", "c4"},
        {@black, "g8", "f6"}
      ])

    assert sq("g1") in Map.get(state.legal_moves, sq("e1"), [])

    assert {:ok, castled} = Chess.handle_action(state, @white, {:move, sq("e1"), sq("g1")})
    assert castled.board[sq("g1")] == {:white, :king}
    assert castled.board[sq("f1")] == {:white, :rook}
    assert castled.board[sq("h1")] == nil
  end

  test "serializes board state and parses JSON move actions" do
    state = new_game()
    serialized = Chess.serialize_state(state)

    assert length(serialized.board) == 64
    assert Enum.at(serialized.board, sq("e1")) == %{color: "white", type: "king"}
    assert serialized.current_mark == "white"

    assert {:ok, {:move, 52, 36, :queen}} =
             Chess.parse_action(%{"type" => "move", "from" => 52, "to" => 36})

    assert {:error, :invalid_action} = Chess.parse_action(%{"type" => "place", "position" => 0})
  end

  describe "automatic draws" do
    @shuffle [
      {@white, "g1", "f3"},
      {@black, "g8", "f6"},
      {@white, "f3", "g1"},
      {@black, "f6", "g8"}
    ]

    test "the third occurrence of a position is a draw" do
      state = play_moves(new_game(), @shuffle ++ Enum.take(@shuffle, 3))
      assert Chess.check_status(state) == :ongoing

      state = play_moves(state, [List.last(@shuffle)])
      assert Chess.check_status(state) == :draw
      assert state.end_reason == :threefold_repetition
    end

    test "losing castling rights makes a different position" do
      open = [{@white, "e2", "e4"}, {@black, "e7", "e5"}]

      kings = [
        {@white, "e1", "e2"},
        {@black, "e8", "e7"},
        {@white, "e2", "e1"},
        {@black, "e7", "e8"}
      ]

      # The first occurrence still had castling rights, so this is only the second repeat
      state = play_moves(new_game(), open ++ kings ++ kings)
      assert Chess.check_status(state) == :ongoing
      assert %{end_reason: :threefold_repetition} = play_moves(state, Enum.take(kings, 2))
    end

    test "50 moves without a capture or pawn move is a draw" do
      state = %{new_game() | quiet_plies: 99}

      assert %{draw?: true, end_reason: :fifty_move_rule} =
               play_moves(state, [{@white, "g1", "f3"}])

      assert %{draw?: false, quiet_plies: 0} = play_moves(state, [{@white, "e2", "e4"}])
    end
  end

  test "marks the checkmated side as checked" do
    state =
      play_moves(new_game(), [
        {@white, "f2", "f3"},
        {@black, "e7", "e5"},
        {@white, "g2", "g4"},
        {@black, "d8", "h4"}
      ])

    assert state.end_reason == :checkmate
    assert state.checked_color == :white
  end

  test "rejects unknown promotion pieces" do
    move = %{"type" => "move", "from" => 8, "to" => 0}

    assert {:ok, {:move, 8, 0, :knight}} =
             Chess.parse_action(Map.put(move, "promotion", "knight"))

    for piece <- ["king", "", 1] do
      assert {:error, :invalid_promotion} = Chess.parse_action(Map.put(move, "promotion", piece))
    end
  end
end
