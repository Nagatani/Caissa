defmodule Caissa.Games.TicTacToeTest do
  use ExUnit.Case, async: true

  alias Caissa.Games
  alias Caissa.Games.TicTacToe

  @p1 "player-1"
  @p2 "player-2"

  defp new_game do
    TicTacToe.init_state(%{players: [@p1, @p2]})
  end

  defp play_moves(state, moves) do
    Enum.reduce(moves, state, fn {player, pos}, acc ->
      {:ok, next_state} = TicTacToe.handle_action(acc, player, {:place, pos})
      next_state
    end)
  end

  describe "behaviour metadata and player counts" do
    test "valid_players_count/0 requires exactly 2 players" do
      assert TicTacToe.valid_players_count() == 2..2
      assert Games.valid_player_count?(TicTacToe, 2)
      refute Games.valid_player_count?(TicTacToe, 1)
      refute Games.valid_player_count?(TicTacToe, 3)
      assert Games.player_bounds(TicTacToe) == {2, 2}
    end

    test "Games registry resolves tic_tac_toe safely" do
      assert {:ok, TicTacToe} = Games.fetch_module("tic_tac_toe")
      assert {:error, :unknown_game} = Games.fetch_module("nonexistent_game")
    end
  end

  describe "init_state/1" do
    test "initializes an empty 3x3 board with player 1 as :x and player 2 as :o" do
      state = new_game()

      assert map_size(state.board) == 9
      assert Enum.all?(0..8, fn pos -> state.board[pos] == nil end)
      assert state.players == %{x: @p1, o: @p2}
      assert state.marks_by_player == %{@p1 => :x, @p2 => :o}
      assert state.current_turn == @p1
      assert state.current_mark == :x
      assert state.move_count == 0
      assert state.winning_line == nil
      assert TicTacToe.check_status(state) == :ongoing
    end

    test "accepts player maps with :id key" do
      state =
        TicTacToe.init_state(%{players: [%{id: @p1, name: "Alice"}, %{id: @p2, name: "Bob"}]})

      assert state.players == %{x: @p1, o: @p2}
      assert state.current_turn == @p1
    end
  end

  describe "handle_action/3 validation" do
    test "alternates turns and records moves" do
      state = new_game()

      assert {:ok, state} = TicTacToe.handle_action(state, @p1, {:place, 4})
      assert state.board[4] == :x
      assert state.current_turn == @p2
      assert state.current_mark == :o
      assert state.last_move == 4

      assert {:ok, state} = TicTacToe.handle_action(state, @p2, %{position: 0})
      assert state.board[0] == :o
      assert state.current_turn == @p1
      assert state.current_mark == :x
      assert state.last_move == 0
    end

    test "rejects move out of turn" do
      state = new_game()
      assert {:error, :not_your_turn} = TicTacToe.handle_action(state, @p2, {:place, 0})
    end

    test "rejects move by non-participant" do
      state = new_game()
      assert {:error, :not_a_player} = TicTacToe.handle_action(state, "spectator-1", {:place, 0})
    end

    test "rejects duplicate placement on occupied cell" do
      state = play_moves(new_game(), [{@p1, 4}])
      assert {:error, :cell_already_taken} = TicTacToe.handle_action(state, @p2, {:place, 4})
    end

    test "rejects invalid board positions" do
      state = new_game()
      assert {:error, :invalid_position} = TicTacToe.handle_action(state, @p1, {:place, -1})
      assert {:error, :invalid_position} = TicTacToe.handle_action(state, @p1, {:place, 9})
      assert {:error, :invalid_position} = TicTacToe.handle_action(state, @p1, :pass)
    end
  end

  describe "check_status/1 win and draw detection" do
    test "detects row victory for player 1 (:x)" do
      state =
        play_moves(new_game(), [
          {@p1, 0},
          {@p2, 3},
          {@p1, 1},
          {@p2, 4},
          {@p1, 2}
        ])

      assert TicTacToe.check_status(state) == {:winner, @p1}
      assert state.winning_line == [0, 1, 2]
      assert state.current_turn == nil

      assert {:error, :game_already_finished} =
               TicTacToe.handle_action(state, @p2, {:place, 5})
    end

    test "detects column victory for player 2 (:o)" do
      state =
        play_moves(new_game(), [
          {@p1, 0},
          {@p2, 1},
          {@p1, 2},
          {@p2, 4},
          {@p1, 3},
          {@p2, 7}
        ])

      assert TicTacToe.check_status(state) == {:winner, @p2}
      assert state.winning_line == [1, 4, 7]
    end

    test "detects diagonal victory" do
      state =
        play_moves(new_game(), [
          {@p1, 2},
          {@p2, 0},
          {@p1, 4},
          {@p2, 1},
          {@p1, 6}
        ])

      assert TicTacToe.check_status(state) == {:winner, @p1}
      assert state.winning_line == [2, 4, 6]
    end

    test "detects draw when all 9 cells are filled with no winner" do
      # X O X
      # X O O
      # O X X
      state =
        play_moves(new_game(), [
          {@p1, 0},
          {@p2, 1},
          {@p1, 2},
          {@p2, 4},
          {@p1, 3},
          {@p2, 5},
          {@p1, 7},
          {@p2, 6},
          {@p1, 8}
        ])

      assert TicTacToe.check_status(state) == :draw
      assert state.winning_line == nil
      assert state.current_turn == nil

      assert {:error, :game_already_finished} =
               TicTacToe.handle_action(state, @p2, {:place, 0})
    end
  end
end
