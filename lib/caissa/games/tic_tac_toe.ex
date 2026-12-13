defmodule Caissa.Games.TicTacToe do
  @moduledoc """
  Reference implementation of Tic-Tac-Toe (3x3) using `Caissa.Game.Behaviour`.

  - Player 1 plays as `:x` (moves first).
  - Player 2 plays as `:o` (moves second).
  - Board positions are indexed `0..8` (row-major: top-left is `0`, bottom-right is `8`).
  - Actions are `{:place, position}` or `%{position: position}` (or an integer `0..8`).
  """

  @behaviour Caissa.Game.Behaviour

  @winning_lines [
    # Rows
    [0, 1, 2],
    [3, 4, 5],
    [6, 7, 8],
    # Columns
    [0, 3, 6],
    [1, 4, 7],
    [2, 5, 8],
    # Diagonals
    [0, 4, 8],
    [2, 4, 6]
  ]

  @type mark :: :x | :o
  @type position :: 0..8

  @type state :: %{
          board: %{position() => mark() | nil},
          players: %{mark() => String.t() | nil},
          marks_by_player: %{String.t() => mark()},
          current_turn: String.t() | nil,
          current_mark: mark(),
          move_count: non_neg_integer(),
          last_move: position() | nil,
          winning_line: [position()] | nil,
          winner: String.t() | nil
        }

  @impl true
  def metadata do
    %{
      id: "tic_tac_toe",
      name: "Tic-Tac-Toe (三目並べ)",
      description: "3×3の盤面で縦・横・斜めに3つ揃えるクラシック対戦ゲーム"
    }
  end

  @impl true
  def valid_players_count, do: 2..2

  @impl true
  def init_state(options \\ %{}) do
    player_ids = extract_player_ids(Map.get(options, :players, []))
    p1 = Enum.at(player_ids, 0)
    p2 = Enum.at(player_ids, 1)

    marks_by_player =
      [{p1, :x}, {p2, :o}]
      |> Enum.reject(fn {id, _mark} -> is_nil(id) end)
      |> Map.new()

    board = Map.new(0..8, fn pos -> {pos, nil} end)

    %{
      board: board,
      players: %{x: p1, o: p2},
      marks_by_player: marks_by_player,
      current_turn: p1,
      current_mark: :x,
      move_count: 0,
      last_move: nil,
      winning_line: nil,
      winner: nil
    }
  end

  @impl true
  def handle_action(state, player_id, action) do
    with :ok <- ensure_game_ongoing(state),
         {:ok, mark} <- fetch_player_mark(state, player_id),
         :ok <- ensure_players_turn(state, player_id),
         {:ok, pos} <- parse_position(action),
         :ok <- ensure_cell_empty(state.board, pos) do
      new_board = Map.put(state.board, pos, mark)
      new_move_count = state.move_count + 1
      winning_line = find_winning_line(new_board, mark)
      winner = if winning_line, do: player_id, else: nil

      {next_mark, next_turn} =
        if winner != nil or new_move_count == 9 do
          {state.current_mark, nil}
        else
          nm = opposite_mark(mark)
          {nm, Map.get(state.players, nm)}
        end

      new_state = %{
        state
        | board: new_board,
          current_mark: next_mark,
          current_turn: next_turn,
          move_count: new_move_count,
          last_move: pos,
          winning_line: winning_line,
          winner: winner
      }

      {:ok, new_state}
    end
  end

  @impl true
  def check_status(%{winner: winner}) when is_binary(winner), do: {:winner, winner}
  def check_status(%{move_count: count}) when count >= 9, do: :draw
  def check_status(_state), do: :ongoing

  @impl true
  def serialize_state(state) do
    board_list =
      Enum.map(0..8, fn pos ->
        case Map.get(state.board, pos) do
          nil -> nil
          mark -> Atom.to_string(mark)
        end
      end)

    marks_by_player =
      Map.new(state.marks_by_player, fn {player_id, mark} ->
        {player_id, Atom.to_string(mark)}
      end)

    %{
      board: board_list,
      players: %{
        x: state.players.x,
        o: state.players.o
      },
      marks_by_player: marks_by_player,
      current_turn: state.current_turn,
      current_mark: Atom.to_string(state.current_mark),
      move_count: state.move_count,
      last_move: state.last_move,
      winning_line: state.winning_line,
      winner: state.winner
    }
  end

  @impl true
  def parse_action(%{"type" => "place", "position" => pos}) when is_integer(pos),
    do: {:ok, {:place, pos}}

  def parse_action(%{"position" => pos}) when is_integer(pos), do: {:ok, {:place, pos}}
  def parse_action(%{"pos" => pos}) when is_integer(pos), do: {:ok, {:place, pos}}
  def parse_action(_), do: {:error, :invalid_action}

  # Private helpers

  defp extract_player_ids(players) when is_list(players) do
    Enum.map(players, fn
      %{id: id} -> id
      id when is_binary(id) -> id
      _ -> nil
    end)
  end

  defp extract_player_ids(_), do: []

  defp ensure_game_ongoing(state) do
    case check_status(state) do
      :ongoing -> :ok
      _ -> {:error, :game_already_finished}
    end
  end

  defp fetch_player_mark(%{marks_by_player: marks_by_player}, player_id) do
    case Map.fetch(marks_by_player, player_id) do
      {:ok, mark} -> {:ok, mark}
      :error -> {:error, :not_a_player}
    end
  end

  defp ensure_players_turn(%{current_turn: current_turn}, player_id)
       when current_turn == player_id,
       do: :ok

  defp ensure_players_turn(_state, _player_id), do: {:error, :not_your_turn}

  defp parse_position({:place, pos}) when is_integer(pos) and pos in 0..8, do: {:ok, pos}
  defp parse_position(%{position: pos}) when is_integer(pos) and pos in 0..8, do: {:ok, pos}
  defp parse_position(pos) when is_integer(pos) and pos in 0..8, do: {:ok, pos}
  defp parse_position(_), do: {:error, :invalid_position}

  defp ensure_cell_empty(board, pos) do
    if Map.get(board, pos) == nil do
      :ok
    else
      {:error, :cell_already_taken}
    end
  end

  defp find_winning_line(board, mark) do
    Enum.find(@winning_lines, fn line ->
      Enum.all?(line, fn pos -> Map.get(board, pos) == mark end)
    end)
  end

  defp opposite_mark(:x), do: :o
  defp opposite_mark(:o), do: :x
end
