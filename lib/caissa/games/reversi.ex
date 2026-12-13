defmodule Caissa.Games.Reversi do
  @moduledoc """
  Reversi (Othello) 8×8 implementation using `Caissa.Game.Behaviour`.

  - Player 1 plays as `:black` (moves first).
  - Player 2 plays as `:white` (moves second).
  - Board positions are indexed `0..63` (row-major: `row * 8 + col`).
  - Automatically handles forced passes when a player has no legal moves,
    and determines victory or draw when neither player can move.
  """

  @behaviour Caissa.Game.Behaviour

  @directions [
    {-1, -1},
    {-1, 0},
    {-1, 1},
    {0, -1},
    {0, 1},
    {1, -1},
    {1, 0},
    {1, 1}
  ]

  @type mark :: :black | :white
  @type position :: 0..63

  @impl true
  def metadata do
    %{
      id: "reversi",
      name: "Reversi (オセロ)",
      description: "8×8の盤面で相手の石を挟んで裏返す定番ボードゲーム"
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
      [{p1, :black}, {p2, :white}]
      |> Enum.reject(fn {id, _} -> is_nil(id) end)
      |> Map.new()

    board =
      Map.new(0..63, fn pos -> {pos, nil} end)
      |> Map.put(27, :white)
      |> Map.put(28, :black)
      |> Map.put(35, :black)
      |> Map.put(36, :white)

    valid_moves = legal_moves(board, :black)

    %{
      board: board,
      players: %{black: p1, white: p2},
      marks_by_player: marks_by_player,
      current_turn: p1,
      current_mark: :black,
      valid_moves: valid_moves,
      scores: count_scores(board),
      move_count: 0,
      last_move: nil,
      last_flipped: [],
      passed_mark: nil,
      winner: nil,
      draw?: false
    }
  end

  @impl true
  def handle_action(state, player_id, action) do
    with :ok <- ensure_ongoing(state),
         {:ok, mark} <- fetch_player_mark(state, player_id),
         :ok <- ensure_players_turn(state, player_id),
         {:ok, pos} <- parse_position(action),
         {:ok, flipped} <- validate_move(state.board, pos, mark) do
      new_board =
        Enum.reduce([pos | flipped], state.board, fn p, acc ->
          Map.put(acc, p, mark)
        end)

      scores = count_scores(new_board)
      opp_mark = opposite_mark(mark)
      opp_moves = legal_moves(new_board, opp_mark)

      {next_mark, next_turn, next_valid_moves, passed_mark, winner, draw?} =
        cond do
          opp_moves != [] ->
            {opp_mark, Map.get(state.players, opp_mark), opp_moves, nil, nil, false}

          true ->
            same_moves = legal_moves(new_board, mark)

            if same_moves != [] do
              {mark, player_id, same_moves, opp_mark, nil, false}
            else
              {w, d} = decide_outcome(scores, state.players)
              {mark, nil, [], nil, w, d}
            end
        end

      new_state = %{
        state
        | board: new_board,
          current_mark: next_mark,
          current_turn: next_turn,
          valid_moves: next_valid_moves,
          scores: scores,
          move_count: state.move_count + 1,
          last_move: pos,
          last_flipped: flipped,
          passed_mark: passed_mark,
          winner: winner,
          draw?: draw?
      }

      {:ok, new_state}
    end
  end

  @impl true
  def check_status(%{winner: winner}) when is_binary(winner), do: {:winner, winner}
  def check_status(%{draw?: true}), do: :draw
  def check_status(_state), do: :ongoing

  @impl true
  def serialize_state(state) do
    board_list =
      Enum.map(0..63, fn pos ->
        case Map.get(state.board, pos) do
          nil -> nil
          mark -> Atom.to_string(mark)
        end
      end)

    marks_by_player =
      Map.new(state.marks_by_player, fn {id, mark} -> {id, Atom.to_string(mark)} end)

    %{
      board: board_list,
      players: %{black: state.players.black, white: state.players.white},
      marks_by_player: marks_by_player,
      current_turn: state.current_turn,
      current_mark: Atom.to_string(state.current_mark),
      valid_moves: state.valid_moves,
      scores: state.scores,
      move_count: state.move_count,
      last_move: state.last_move,
      last_flipped: state.last_flipped,
      passed_mark: if(state.passed_mark, do: Atom.to_string(state.passed_mark)),
      winner: state.winner,
      draw: state.draw?
    }
  end

  @impl true
  def parse_action(%{"type" => "place", "position" => pos}) when is_integer(pos),
    do: {:ok, {:place, pos}}

  def parse_action(%{"position" => pos}) when is_integer(pos), do: {:ok, {:place, pos}}
  def parse_action(%{"pos" => pos}) when is_integer(pos), do: {:ok, {:place, pos}}
  def parse_action(_), do: {:error, :invalid_action}

  # Board logic helpers

  @doc false
  def legal_moves(board, mark) do
    0..63
    |> Enum.filter(fn pos ->
      Map.get(board, pos) == nil and flipped_positions(board, pos, mark) != []
    end)
  end

  defp validate_move(board, pos, mark) do
    if Map.get(board, pos) != nil do
      {:error, :cell_already_taken}
    else
      case flipped_positions(board, pos, mark) do
        [] -> {:error, :illegal_move}
        flipped -> {:ok, flipped}
      end
    end
  end

  defp flipped_positions(board, pos, mark) do
    row = div(pos, 8)
    col = rem(pos, 8)
    opp = opposite_mark(mark)

    Enum.flat_map(@directions, fn {dr, dc} ->
      collect_flips(board, row + dr, col + dc, dr, dc, mark, opp, [])
    end)
  end

  defp collect_flips(_board, r, c, _dr, _dc, _mark, _opp, _acc)
       when r < 0 or r > 7 or c < 0 or c > 7,
       do: []

  defp collect_flips(board, r, c, dr, dc, mark, opp, acc) do
    pos = r * 8 + c

    case Map.get(board, pos) do
      ^opp -> collect_flips(board, r + dr, c + dc, dr, dc, mark, opp, [pos | acc])
      ^mark -> acc
      _ -> []
    end
  end

  defp count_scores(board) do
    Enum.reduce(board, %{black: 0, white: 0}, fn
      {_pos, :black}, acc -> %{acc | black: acc.black + 1}
      {_pos, :white}, acc -> %{acc | white: acc.white + 1}
      _, acc -> acc
    end)
  end

  defp decide_outcome(%{black: b, white: w}, players) do
    cond do
      b > w -> {players.black, false}
      w > b -> {players.white, false}
      true -> {nil, true}
    end
  end

  defp extract_player_ids(players) when is_list(players) do
    Enum.map(players, fn
      %{id: id} -> id
      id when is_binary(id) -> id
      _ -> nil
    end)
  end

  defp extract_player_ids(_), do: []

  defp ensure_ongoing(state) do
    case check_status(state) do
      :ongoing -> :ok
      _ -> {:error, :game_already_finished}
    end
  end

  defp fetch_player_mark(%{marks_by_player: marks}, player_id) do
    case Map.fetch(marks, player_id) do
      {:ok, mark} -> {:ok, mark}
      :error -> {:error, :not_a_player}
    end
  end

  defp ensure_players_turn(%{current_turn: turn}, player_id) when turn == player_id, do: :ok
  defp ensure_players_turn(_, _), do: {:error, :not_your_turn}

  defp parse_position({:place, pos}) when is_integer(pos) and pos in 0..63, do: {:ok, pos}
  defp parse_position(%{position: pos}) when is_integer(pos) and pos in 0..63, do: {:ok, pos}
  defp parse_position(pos) when is_integer(pos) and pos in 0..63, do: {:ok, pos}
  defp parse_position(_), do: {:error, :invalid_position}

  defp opposite_mark(:black), do: :white
  defp opposite_mark(:white), do: :black
end
