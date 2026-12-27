defmodule Caissa.Games.ConformanceTest do
  use ExUnit.Case, async: true

  import Caissa.GameConformance, only: [check: 2, check: 3]

  alias Caissa.Games

  defp place(state, _player_id) do
    %{"type" => "place", "position" => Enum.random(state.valid_moves)}
  end

  test "every registered game is checked here" do
    checked =
      [Games.TicTacToe, Games.Reversi, Games.Chess, Games.ConnectFour] ++
        [Games.ColorReversi, Games.NumberPick]

    assert Enum.sort(Games.list_games()) == Enum.sort(checked)
  end

  test "Tic-Tac-Toe" do
    check(Games.TicTacToe, fn state, _player_id ->
      %{"type" => "place", "position" => Enum.random(for {pos, nil} <- state.board, do: pos)}
    end)
  end

  test "Reversi", do: check(Games.Reversi, &place/2)

  test "Color Reversi", do: check(Games.ColorReversi, &place/2)

  test "Connect Four" do
    check(Games.ConnectFour, fn state, _player_id ->
      %{"type" => "drop", "column" => Enum.random(for col <- 0..6, !state.board[col], do: col)}
    end)
  end

  test "Chess" do
    check(
      Games.Chess,
      fn state, _player_id ->
        {from, targets} = state.legal_moves |> Enum.reject(&match?({_, []}, &1)) |> Enum.random()
        promotion = Enum.random(~w(queen rook bishop knight))

        %{
          "type" => "move",
          "from" => from,
          "to" => Enum.random(targets),
          "promotion" => promotion
        }
      end,
      matches: 3
    )
  end

  test "Number Pick" do
    check(Games.NumberPick, fn state, _player_id ->
      %{"type" => "pick", "number" => Enum.random(1..state.max_number)}
    end)
  end
end
