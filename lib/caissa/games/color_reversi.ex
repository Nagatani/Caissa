defmodule Caissa.Games.ColorReversi do
  @moduledoc """
  Reversi for 2-4 players on an 8×8 board, and the reference for turn-based games with
  more than two players.

  ## Rules

    * Stones of *any* other colour are flipped when enclosed in a straight line between the
      new stone and another stone of the player's colour.
    * If a player can flip something, they must. Otherwise they may place a stone next to
      any existing stone (diagonals included), so nobody is ever out of the game.
    * With 2 or 3 players the free centre squares hold neutral stones, which belong to nobody.
    * The match ends when the board is full. Players are ranked by number of stones.

  ## Multiplayer handling

    * Each turn has a time limit; when it runs out the turn is skipped.
    * A player who leaves is removed from the turn order. Their stones stay on the board
      and can be flipped. Leavers rank below everyone else, the earliest last.
  """

  @behaviour Caissa.Game.Behaviour

  @size 8
  @cells @size * @size
  @turn_ms :timer.seconds(60)
  @marks [:red, :blue, :green, :yellow]
  @centre [27, 28, 36, 35]
  @directions for dr <- -1..1, dc <- -1..1, {dr, dc} != {0, 0}, do: {dr, dc}

  @type mark :: :red | :blue | :green | :yellow
  @type position :: 0..63

  @impl true
  def metadata do
    %{
      id: "color_reversi",
      name: "Color Reversi (4色リバーシ)",
      description: "2〜4人で石を挟み合い、最も多くのマスを自分の色にする陣取りゲーム"
    }
  end

  @impl true
  def valid_players_count, do: 2..4

  @impl true
  def init_state(options) do
    order =
      Enum.map(options.players, fn player -> if is_map(player), do: player.id, else: player end)

    marks_by_player = order |> Enum.zip(@marks) |> Map.new()

    centre_marks = Enum.map(order, &marks_by_player[&1])

    board =
      0..(@cells - 1)
      |> Map.new(&{&1, nil})
      |> Map.merge(place_centre(centre_marks))

    state = %{
      board: board,
      order: order,
      marks_by_player: marks_by_player,
      current_turn: hd(order),
      current_mark: hd(centre_marks),
      valid_moves: [],
      scores: %{},
      move_count: 0,
      last_move: nil,
      last_flipped: [],
      skipped_player: nil,
      left: [],
      finished?: false
    }

    {:ok, start_turn(state, hd(order)), turn_timer()}
  end

  @impl true
  def handle_action(%{current_turn: turn}, player_id, _action) when turn != player_id do
    {:error, :not_your_turn}
  end

  def handle_action(state, player_id, {:place, position}) do
    cond do
      position not in 0..(@cells - 1)//1 -> {:error, :invalid_position}
      state.board[position] != nil -> {:error, :cell_already_taken}
      position not in state.valid_moves -> {:error, :illegal_move}
      true -> {:ok, state |> place(position) |> end_turn(player_id), turn_timer()}
    end
  end

  def handle_action(_state, _player_id, _action), do: {:error, :invalid_action}

  @impl true
  def handle_timeout(state, :turn) do
    skipped = state.current_turn
    {:ok, %{end_turn(state, skipped) | skipped_player: skipped}, turn_timer()}
  end

  @impl true
  def handle_player_left(state, player_id) do
    next = next_player(state.order, player_id)
    state = %{state | order: List.delete(state.order, player_id), left: [player_id | state.left]}

    cond do
      match?([_], state.order) -> {:ok, finish(state)}
      state.current_turn == player_id -> {:ok, start_turn(state, next), turn_timer()}
      true -> {:ok, state}
    end
  end

  @impl true
  def check_status(%{finished?: false}), do: :ongoing

  def check_status(state) do
    ranked =
      state.order
      |> Enum.group_by(&score(state, &1))
      |> Enum.sort(:desc)
      |> Enum.map(fn {_score, player_ids} -> player_ids end)

    {:finished, %{rankings: ranked ++ Enum.map(state.left, &[&1])}}
  end

  @impl true
  def serialize_state(state) do
    %{
      rows: @size,
      cols: @size,
      board: for(position <- 0..(@cells - 1), do: state.board[position]),
      order: state.order,
      marks_by_player: state.marks_by_player,
      current_turn: state.current_turn,
      current_mark: state.current_mark,
      valid_moves: state.valid_moves,
      scores: state.scores,
      move_count: state.move_count,
      last_move: state.last_move,
      last_flipped: state.last_flipped,
      skipped_player: state.skipped_player
    }
  end

  @impl true
  def parse_action(%{"type" => "place", "position" => position}) when is_integer(position) do
    {:ok, {:place, position}}
  end

  def parse_action(_payload), do: {:error, :invalid_action}

  # Two players sit diagonally so that both start with a flipping move
  defp place_centre([first, second]) do
    Map.new(Enum.zip(@centre, [first, :neutral, second, :neutral]))
  end

  defp place_centre(marks) do
    @centre |> Enum.zip(marks ++ [:neutral]) |> Map.new()
  end

  defp turn_timer, do: [{:timer, :turn, @turn_ms}]

  defp place(state, position) do
    mark = state.current_mark
    flipped = flips(state.board, position, mark)
    board = Enum.reduce([position | flipped], state.board, &Map.put(&2, &1, mark))

    %{
      state
      | board: board,
        move_count: state.move_count + 1,
        last_move: position,
        last_flipped: flipped
    }
  end

  defp end_turn(state, player_id) do
    if Enum.any?(state.board, fn {_position, mark} -> is_nil(mark) end) do
      start_turn(state, next_player(state.order, player_id))
    else
      finish(state)
    end
  end

  defp start_turn(state, player_id) do
    mark = state.marks_by_player[player_id]

    %{
      state
      | current_turn: player_id,
        current_mark: mark,
        valid_moves: legal_moves(state.board, mark),
        scores: count_scores(state),
        skipped_player: nil
    }
  end

  defp finish(state) do
    %{state | finished?: true, current_turn: nil, valid_moves: [], scores: count_scores(state)}
  end

  defp next_player(order, player_id) do
    index = Enum.find_index(order, &(&1 == player_id))
    Enum.at(order, rem(index + 1, length(order)))
  end

  defp count_scores(state) do
    counts = Enum.frequencies(Map.values(state.board))
    Map.new(state.marks_by_player, fn {_id, mark} -> {mark, Map.get(counts, mark, 0)} end)
  end

  defp score(state, player_id), do: state.scores[state.marks_by_player[player_id]]

  @doc false
  def legal_moves(board, mark) do
    empty = for position <- 0..(@cells - 1), is_nil(board[position]), do: position

    case Enum.filter(empty, &(flips(board, &1, mark) != [])) do
      [] -> Enum.filter(empty, &next_to_stone?(board, &1))
      flipping -> flipping
    end
  end

  defp next_to_stone?(board, position) do
    Enum.any?(@directions, fn direction ->
      case step(position, direction) do
        nil -> false
        neighbour -> board[neighbour] != nil
      end
    end)
  end

  defp flips(board, position, mark) do
    Enum.flat_map(@directions, &enclosed(board, step(position, &1), &1, mark, []))
  end

  # Collects other colours until the player's own stone; an edge or gap encloses nothing
  defp enclosed(_board, nil, _direction, _mark, _acc), do: []

  defp enclosed(board, position, direction, mark, acc) do
    case board[position] do
      nil -> []
      ^mark -> acc
      _other -> enclosed(board, step(position, direction), direction, mark, [position | acc])
    end
  end

  defp step(position, {dr, dc}) do
    row = div(position, @size) + dr
    col = rem(position, @size) + dc
    if row in 0..(@size - 1)//1 and col in 0..(@size - 1)//1, do: row * @size + col
  end
end
