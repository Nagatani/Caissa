defmodule Caissa.Games.ConnectFourTest do
  use ExUnit.Case, async: true

  alias Caissa.Games
  alias Caissa.Games.ConnectFour

  @p1 "red-player"
  @p2 "yellow-player"

  defp new_game do
    ConnectFour.init_state(%{players: [@p1, @p2]})
  end

  defp play_columns(state, moves) do
    Enum.reduce(moves, state, fn {player, col}, acc ->
      {:ok, next} = ConnectFour.handle_action(acc, player, {:drop, col})
      next
    end)
  end

  test "is registered in Caissa.Games and initializes 7x6 empty board" do
    assert {:ok, ConnectFour} = Games.fetch_module("connect_four")
    state = new_game()

    assert state.rows == 6
    assert state.cols == 7
    assert map_size(state.board) == 42
    assert state.current_turn == @p1
    assert state.current_mark == :red
    assert ConnectFour.check_status(state) == :ongoing
  end

  test "drops discs to the lowest available row in a column and rejects full column" do
    state =
      play_columns(new_game(), [
        {@p1, 3},
        {@p2, 3},
        {@p1, 3},
        {@p2, 3},
        {@p1, 3},
        {@p2, 3}
      ])

    # Bottom row (row 5, col 3) = 5*7+3 = 38 is :red; top row (row 0, col 3) = 3 is :yellow
    assert state.board[38] == :red
    assert state.board[3] == :yellow
    assert {:error, :column_full} = ConnectFour.handle_action(state, @p1, {:drop, 3})
    assert {:error, :invalid_column} = ConnectFour.handle_action(state, @p1, {:drop, 7})
    assert {:error, :not_your_turn} = ConnectFour.handle_action(state, @p2, {:drop, 0})
  end

  test "detects horizontal 4-in-a-row victory" do
    state =
      play_columns(new_game(), [
        {@p1, 0},
        {@p2, 0},
        {@p1, 1},
        {@p2, 1},
        {@p1, 2},
        {@p2, 2},
        {@p1, 3}
      ])

    assert ConnectFour.check_status(state) == {:winner, @p1}
    assert Enum.sort(state.winning_line) == [35, 36, 37, 38]
    assert state.current_turn == nil
    assert {:error, :game_already_finished} = ConnectFour.handle_action(state, @p2, {:drop, 4})
  end

  test "detects diagonal 4-in-a-row victory" do
    # Red builds diagonal (5,0)=35, (4,1)=29, (3,2)=23, (2,3)=17
    state =
      play_columns(new_game(), [
        {@p1, 0},
        {@p2, 1},
        {@p1, 1},
        {@p2, 2},
        {@p1, 3},
        {@p2, 2},
        {@p1, 2},
        {@p2, 3},
        {@p1, 5},
        {@p2, 3},
        {@p1, 3}
      ])

    assert ConnectFour.check_status(state) == {:winner, @p1}
    assert Enum.sort(state.winning_line) == [17, 23, 29, 35]
  end

  test "serializes state and parses external JSON drop actions" do
    state = new_game()
    serialized = ConnectFour.serialize_state(state)

    assert serialized.rows == 6
    assert serialized.cols == 7
    assert length(serialized.board) == 42
    assert serialized.current_mark == "red"

    assert {:ok, {:drop, 3}} = ConnectFour.parse_action(%{"type" => "drop", "column" => 3})
    assert {:ok, {:drop, 4}} = ConnectFour.parse_action(%{"col" => 4})
    assert {:error, :invalid_action} = ConnectFour.parse_action(%{"type" => "place", "pos" => 0})
  end
end
