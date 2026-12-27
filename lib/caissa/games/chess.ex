defmodule Caissa.Games.Chess do
  @moduledoc """
  Full 8×8 Chess implementation using `Caissa.Game.Behaviour`.

  - Player 1 plays as `:white` (moves first, bottom rank `row 7`).
  - Player 2 plays as `:black` (moves second, top rank `row 0`).
  - Board positions are indexed `0..63` (`row * 8 + col`, `0` = a8, `63` = h1).
  - Supports all standard rules: piece movement, check detection, self-check filtering,
    castling (kingside & queenside), en passant, pawn promotion (defaults to `:queen`),
    checkmate, stalemate, and insufficient material draw.
  - Threefold repetition and the 50-move rule end the game as a draw automatically,
    without a claim, so a match can never go on forever.
  """

  @behaviour Caissa.Game.Behaviour

  @knight_offsets [{-2, -1}, {-2, 1}, {-1, -2}, {-1, 2}, {1, -2}, {1, 2}, {2, -1}, {2, 1}]
  @king_offsets [{-1, -1}, {-1, 0}, {-1, 1}, {0, -1}, {0, 1}, {1, -1}, {1, 0}, {1, 1}]
  @bishop_dirs [{-1, -1}, {-1, 1}, {1, -1}, {1, 1}]
  @rook_dirs [{-1, 0}, {1, 0}, {0, -1}, {0, 1}]
  @queen_dirs @bishop_dirs ++ @rook_dirs

  @back_rank [:rook, :knight, :bishop, :queen, :king, :bishop, :knight, :rook]
  @valid_promotions [:queen, :rook, :bishop, :knight]

  # 50 moves by each side without a capture or pawn move
  @max_quiet_plies 100

  @type color :: :white | :black
  @type piece_type :: :king | :queen | :rook | :bishop | :knight | :pawn
  @type piece :: {color(), piece_type()}
  @type position :: 0..63

  @impl true
  def metadata do
    %{
      id: "chess",
      name: "Chess (チェス)",
      description: "8×8の盤面でチェックメイトを狙う戦略ボードゲームの王様"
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
      [{p1, :white}, {p2, :black}]
      |> Enum.reject(fn {id, _} -> is_nil(id) end)
      |> Map.new()

    board = initial_board()
    castling = %{white_k: true, white_q: true, black_k: true, black_q: true}
    legal_moves = compute_legal_moves_map(board, :white, castling, nil)

    %{
      board: board,
      players: %{white: p1, black: p2},
      marks_by_player: marks_by_player,
      current_turn: p1,
      current_mark: :white,
      castling: castling,
      en_passant: nil,
      legal_moves: legal_moves,
      in_check?: false,
      checked_color: nil,
      quiet_plies: 0,
      positions: %{position_key(board, :white, castling, nil, legal_moves) => 1},
      captured: %{white: [], black: []},
      move_count: 0,
      last_move: nil,
      winner: nil,
      draw?: false,
      end_reason: nil
    }
  end

  @impl true
  def handle_action(state, player_id, action) do
    with :ok <- ensure_ongoing(state),
         {:ok, color} <- fetch_player_color(state, player_id),
         :ok <- ensure_players_turn(state, player_id),
         {:ok, {from, to, promo}} <- parse_move(action),
         :ok <- ensure_legal_move(state.legal_moves, from, to) do
      {new_board, captured_piece, new_en_passant} =
        apply_move(state.board, from, to, color, promo, state.en_passant)

      new_castling = update_castling_rights(state.castling, state.board, from, to)
      new_captured = record_capture(state.captured, color, captured_piece)

      opp_color = opposite_color(color)
      opp_in_check? = king_in_check?(new_board, opp_color)

      opp_legal_moves =
        compute_legal_moves_map(new_board, opp_color, new_castling, new_en_passant)

      irreversible? = captured_piece != nil or match?({_, :pawn}, state.board[from])
      quiet_plies = if irreversible?, do: 0, else: state.quiet_plies + 1

      key = position_key(new_board, opp_color, new_castling, new_en_passant, opp_legal_moves)
      # Earlier positions cannot come back after an irreversible move
      seen = if irreversible?, do: %{}, else: state.positions
      positions = Map.update(seen, key, 1, &(&1 + 1))

      {next_mark, next_turn, winner, draw?, end_reason} =
        cond do
          map_size(opp_legal_moves) == 0 and opp_in_check? ->
            {color, nil, player_id, false, :checkmate}

          map_size(opp_legal_moves) == 0 ->
            {color, nil, nil, true, :stalemate}

          insufficient_material?(new_board) ->
            {color, nil, nil, true, :insufficient_material}

          positions[key] >= 3 ->
            {color, nil, nil, true, :threefold_repetition}

          quiet_plies >= @max_quiet_plies ->
            {color, nil, nil, true, :fifty_move_rule}

          true ->
            {opp_color, Map.get(state.players, opp_color), nil, false, nil}
        end

      new_state = %{
        state
        | board: new_board,
          current_mark: next_mark,
          current_turn: next_turn,
          castling: new_castling,
          en_passant: new_en_passant,
          legal_moves: if(next_turn, do: opp_legal_moves, else: %{}),
          in_check?: opp_in_check?,
          checked_color: if(opp_in_check?, do: opp_color),
          quiet_plies: quiet_plies,
          positions: positions,
          captured: new_captured,
          move_count: state.move_count + 1,
          last_move: {from, to},
          winner: winner,
          draw?: draw?,
          end_reason: end_reason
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
          {color, type} -> %{color: Atom.to_string(color), type: Atom.to_string(type)}
        end
      end)

    legal_moves =
      Map.new(state.legal_moves, fn {from, tos} ->
        {Integer.to_string(from), tos}
      end)

    marks_by_player =
      Map.new(state.marks_by_player, fn {id, color} -> {id, Atom.to_string(color)} end)

    last_move =
      case state.last_move do
        {from, to} -> %{from: from, to: to}
        _ -> nil
      end

    %{
      board: board_list,
      players: %{white: state.players.white, black: state.players.black},
      marks_by_player: marks_by_player,
      current_turn: state.current_turn,
      current_mark: Atom.to_string(state.current_mark),
      legal_moves: legal_moves,
      in_check: state.in_check?,
      captured: %{
        white: Enum.map(state.captured.white, &Atom.to_string/1),
        black: Enum.map(state.captured.black, &Atom.to_string/1)
      },
      move_count: state.move_count,
      last_move: last_move,
      winner: state.winner,
      draw: state.draw?,
      end_reason: if(state.end_reason, do: Atom.to_string(state.end_reason))
    }
  end

  @impl true
  def parse_action(%{"from" => from, "to" => to} = payload)
      when is_integer(from) and is_integer(to) do
    with {:ok, promo} <- parse_promotion(Map.get(payload, "promotion")) do
      {:ok, {:move, from, to, promo}}
    end
  end

  def parse_action(_), do: {:error, :invalid_action}

  # Board setup

  defp initial_board do
    base = Map.new(0..63, fn pos -> {pos, nil} end)

    base
    |> put_rank(0, :black, @back_rank)
    |> put_rank(1, :black, List.duplicate(:pawn, 8))
    |> put_rank(6, :white, List.duplicate(:pawn, 8))
    |> put_rank(7, :white, @back_rank)
  end

  defp put_rank(board, row, color, types) do
    types
    |> Enum.with_index()
    |> Enum.reduce(board, fn {type, col}, acc ->
      Map.put(acc, row * 8 + col, {color, type})
    end)
  end

  # Move generation & legality

  defp compute_legal_moves_map(board, color, castling, en_passant) do
    Enum.reduce(0..63, %{}, fn from, acc ->
      case Map.get(board, from) do
        {^color, _type} ->
          targets =
            pseudo_legal_targets(board, from, color, castling, en_passant)
            |> Enum.filter(fn to ->
              {next_board, _, _} = apply_move(board, from, to, color, :queen, en_passant)
              not king_in_check?(next_board, color)
            end)

          if targets != [], do: Map.put(acc, from, targets), else: acc

        _ ->
          acc
      end
    end)
  end

  defp pseudo_legal_targets(board, from, color, castling, en_passant) do
    row = div(from, 8)
    col = rem(from, 8)

    case Map.get(board, from) do
      {^color, :pawn} -> pawn_moves(board, row, col, color, en_passant)
      {^color, :knight} -> step_moves(board, row, col, color, @knight_offsets)
      {^color, :bishop} -> slide_moves(board, row, col, color, @bishop_dirs)
      {^color, :rook} -> slide_moves(board, row, col, color, @rook_dirs)
      {^color, :queen} -> slide_moves(board, row, col, color, @queen_dirs)
      {^color, :king} -> king_moves(board, row, col, color, castling)
      _ -> []
    end
  end

  defp pawn_moves(board, row, col, color, en_passant) do
    {dir, start_row} = if color == :white, do: {-1, 6}, else: {1, 1}
    opp = opposite_color(color)
    one_row = row + dir

    forward =
      if in_bounds?(one_row, col) and Map.get(board, one_row * 8 + col) == nil do
        one_pos = one_row * 8 + col
        two_row = row + 2 * dir

        if row == start_row and in_bounds?(two_row, col) and
             Map.get(board, two_row * 8 + col) == nil do
          [one_pos, two_row * 8 + col]
        else
          [one_pos]
        end
      else
        []
      end

    captures =
      [-1, 1]
      |> Enum.reduce([], fn dc, acc ->
        c = col + dc

        if in_bounds?(one_row, c) do
          target = one_row * 8 + c

          cond do
            match?({^opp, _}, Map.get(board, target)) -> [target | acc]
            target == en_passant -> [target | acc]
            true -> acc
          end
        else
          acc
        end
      end)

    forward ++ captures
  end

  defp step_moves(board, row, col, color, offsets) do
    Enum.reduce(offsets, [], fn {dr, dc}, acc ->
      r = row + dr
      c = col + dc

      if in_bounds?(r, c) do
        pos = r * 8 + c

        case Map.get(board, pos) do
          {^color, _} -> acc
          _ -> [pos | acc]
        end
      else
        acc
      end
    end)
  end

  defp slide_moves(board, row, col, color, dirs) do
    Enum.flat_map(dirs, fn {dr, dc} ->
      slide_ray(board, row + dr, col + dc, dr, dc, color, [])
    end)
  end

  defp slide_ray(_board, r, c, _dr, _dc, _color, acc) when r < 0 or r > 7 or c < 0 or c > 7,
    do: acc

  defp slide_ray(board, r, c, dr, dc, color, acc) do
    pos = r * 8 + c

    case Map.get(board, pos) do
      nil -> slide_ray(board, r + dr, c + dc, dr, dc, color, [pos | acc])
      {^color, _} -> acc
      {_opp, _} -> [pos | acc]
    end
  end

  defp king_moves(board, row, col, color, castling) do
    normal = step_moves(board, row, col, color, @king_offsets)
    castling_moves = castle_targets(board, row, col, color, castling)
    normal ++ castling_moves
  end

  defp castle_targets(board, row, col, color, castling) do
    home_row = if color == :white, do: 7, else: 0
    opp = opposite_color(color)

    if row != home_row or col != 4 or square_attacked?(board, home_row * 8 + 4, opp) do
      []
    else
      {k_key, q_key} =
        if color == :white, do: {:white_k, :white_q}, else: {:black_k, :black_q}

      kingside =
        if Map.get(castling, k_key) and
             Map.get(board, home_row * 8 + 5) == nil and
             Map.get(board, home_row * 8 + 6) == nil and
             Map.get(board, home_row * 8 + 7) == {color, :rook} and
             not square_attacked?(board, home_row * 8 + 5, opp) and
             not square_attacked?(board, home_row * 8 + 6, opp) do
          [home_row * 8 + 6]
        else
          []
        end

      queenside =
        if Map.get(castling, q_key) and
             Map.get(board, home_row * 8 + 3) == nil and
             Map.get(board, home_row * 8 + 2) == nil and
             Map.get(board, home_row * 8 + 1) == nil and
             Map.get(board, home_row * 8 + 0) == {color, :rook} and
             not square_attacked?(board, home_row * 8 + 3, opp) and
             not square_attacked?(board, home_row * 8 + 2, opp) do
          [home_row * 8 + 2]
        else
          []
        end

      kingside ++ queenside
    end
  end

  defp king_in_check?(board, color) do
    case find_king(board, color) do
      nil -> false
      king_pos -> square_attacked?(board, king_pos, opposite_color(color))
    end
  end

  defp find_king(board, color) do
    Enum.find_value(board, fn
      {pos, {^color, :king}} -> pos
      _ -> nil
    end)
  end

  defp square_attacked?(board, target_pos, by_color) do
    tr = div(target_pos, 8)
    tc = rem(target_pos, 8)

    pawn_attacks?(board, tr, tc, by_color) or
      step_attacks?(board, tr, tc, by_color, :knight, @knight_offsets) or
      step_attacks?(board, tr, tc, by_color, :king, @king_offsets) or
      ray_attacks?(board, tr, tc, by_color, [:bishop, :queen], @bishop_dirs) or
      ray_attacks?(board, tr, tc, by_color, [:rook, :queen], @rook_dirs)
  end

  defp pawn_attacks?(board, tr, tc, by_color) do
    # A pawn of `by_color` attacks (tr, tc) from row (tr + 1) if white, or (tr - 1) if black
    src_row = if by_color == :white, do: tr + 1, else: tr - 1

    Enum.any?([-1, 1], fn dc ->
      c = tc + dc
      in_bounds?(src_row, c) and Map.get(board, src_row * 8 + c) == {by_color, :pawn}
    end)
  end

  defp step_attacks?(board, tr, tc, by_color, piece_type, offsets) do
    Enum.any?(offsets, fn {dr, dc} ->
      r = tr + dr
      c = tc + dc
      in_bounds?(r, c) and Map.get(board, r * 8 + c) == {by_color, piece_type}
    end)
  end

  defp ray_attacks?(board, tr, tc, by_color, types, dirs) do
    Enum.any?(dirs, fn {dr, dc} ->
      ray_hits_attacker?(board, tr + dr, tc + dc, dr, dc, by_color, types)
    end)
  end

  defp ray_hits_attacker?(_board, r, c, _dr, _dc, _by_color, _types)
       when r < 0 or r > 7 or c < 0 or c > 7,
       do: false

  defp ray_hits_attacker?(board, r, c, dr, dc, by_color, types) do
    case Map.get(board, r * 8 + c) do
      nil -> ray_hits_attacker?(board, r + dr, c + dc, dr, dc, by_color, types)
      {^by_color, type} -> type in types
      _ -> false
    end
  end

  # Apply move

  defp apply_move(board, from, to, color, promo, en_passant) do
    piece = Map.get(board, from)
    target_piece = Map.get(board, to)
    from_row = div(from, 8)
    from_col = rem(from, 8)
    to_row = div(to, 8)
    to_col = rem(to, 8)

    board =
      board
      |> Map.put(from, nil)
      |> Map.put(to, maybe_promote(piece, to_row, promo))

    # Handle en passant capture
    {board, captured_piece} =
      if piece == {color, :pawn} and to == en_passant and target_piece == nil do
        ep_captured_pos = from_row * 8 + to_col
        {Map.put(board, ep_captured_pos, nil), Map.get(board, ep_captured_pos)}
      else
        {board, target_piece}
      end

    # Handle castling rook movement
    board =
      if piece == {color, :king} and abs(to_col - from_col) == 2 do
        if to_col == 6 do
          board
          |> Map.put(from_row * 8 + 7, nil)
          |> Map.put(from_row * 8 + 5, {color, :rook})
        else
          board
          |> Map.put(from_row * 8 + 0, nil)
          |> Map.put(from_row * 8 + 3, {color, :rook})
        end
      else
        board
      end

    # Set next en passant target square if pawn advanced 2 squares
    next_en_passant =
      if piece == {color, :pawn} and abs(to_row - from_row) == 2 do
        div(from_row + to_row, 2) * 8 + from_col
      else
        nil
      end

    {board, captured_piece, next_en_passant}
  end

  defp maybe_promote({:white, :pawn}, 0, promo), do: {:white, promo}
  defp maybe_promote({:black, :pawn}, 7, promo), do: {:black, promo}
  defp maybe_promote(piece, _to_row, _promo), do: piece

  defp update_castling_rights(castling, board, from, to) do
    castling
    |> disable_if(from == 60 or Map.get(board, from) == {:white, :king}, [:white_k, :white_q])
    |> disable_if(from == 4 or Map.get(board, from) == {:black, :king}, [:black_k, :black_q])
    |> disable_if(from == 63 or to == 63, [:white_k])
    |> disable_if(from == 56 or to == 56, [:white_q])
    |> disable_if(from == 7 or to == 7, [:black_k])
    |> disable_if(from == 0 or to == 0, [:black_q])
  end

  defp disable_if(castling, true, keys), do: Enum.reduce(keys, castling, &Map.put(&2, &1, false))
  defp disable_if(castling, false, _keys), do: castling

  defp record_capture(captured, _color, nil), do: captured

  defp record_capture(captured, color, {_cap_color, type}) do
    Map.update!(captured, color, &(&1 ++ [type]))
  end

  defp insufficient_material?(board) do
    pieces =
      board
      |> Map.values()
      |> Enum.reject(&is_nil/1)
      |> Enum.map(fn {_c, type} -> type end)
      |> Enum.sort()

    pieces in [
      [:king, :king],
      [:bishop, :king, :king],
      [:king, :king, :knight]
    ]
  end

  # Validation helpers

  defp extract_player_ids(players) when is_list(players) do
    Enum.map(players, fn
      %{id: id} -> id
      id when is_binary(id) -> id
      _ -> nil
    end)
  end

  defp extract_player_ids(_), do: []

  @doc """
  Returns whether moving from `from` to `to` promotes a pawn, so the player must choose a piece.
  """
  @spec promotion?(map(), position(), position()) :: boolean()
  def promotion?(board, from, to) do
    match?({_color, :pawn}, board[from]) and div(to, 8) in [0, 7]
  end

  defp ensure_ongoing(state) do
    case check_status(state) do
      :ongoing -> :ok
      _ -> {:error, :game_already_finished}
    end
  end

  defp fetch_player_color(%{marks_by_player: marks}, player_id) do
    case Map.fetch(marks, player_id) do
      {:ok, color} -> {:ok, color}
      :error -> {:error, :not_a_player}
    end
  end

  defp ensure_players_turn(%{current_turn: turn}, player_id) when turn == player_id, do: :ok
  defp ensure_players_turn(_, _), do: {:error, :not_your_turn}

  defp parse_move({:move, from, to}) when from in 0..63 and to in 0..63,
    do: {:ok, {from, to, :queen}}

  defp parse_move({:move, from, to, promo})
       when from in 0..63 and to in 0..63 and promo in @valid_promotions,
       do: {:ok, {from, to, promo}}

  defp parse_move(%{from: from, to: to} = map) when from in 0..63 and to in 0..63 do
    promo = Map.get(map, :promotion, :queen)
    if promo in @valid_promotions, do: {:ok, {from, to, promo}}, else: {:error, :invalid_move}
  end

  defp parse_move(_), do: {:error, :invalid_move}

  defp ensure_legal_move(legal_moves, from, to) do
    if to in Map.get(legal_moves, from, []) do
      :ok
    else
      {:error, :illegal_move}
    end
  end

  defp parse_promotion(nil), do: {:ok, :queen}
  defp parse_promotion("queen"), do: {:ok, :queen}
  defp parse_promotion("rook"), do: {:ok, :rook}
  defp parse_promotion("bishop"), do: {:ok, :bishop}
  defp parse_promotion("knight"), do: {:ok, :knight}
  defp parse_promotion(_), do: {:error, :invalid_promotion}

  # Positions are equal when the same moves are possible, so an en passant square only
  # counts while a pawn can actually capture there
  defp position_key(board, color, castling, en_passant, legal_moves) do
    capturable? =
      en_passant != nil and
        Enum.any?(legal_moves, fn {from, targets} ->
          board[from] == {color, :pawn} and en_passant in targets
        end)

    # A digest keeps the state small, since it is copied to every viewer
    {board, color, castling, capturable? && en_passant}
    |> :erlang.term_to_binary([:deterministic])
    |> :erlang.md5()
  end

  defp in_bounds?(r, c), do: r in 0..7 and c in 0..7
  defp opposite_color(:white), do: :black
  defp opposite_color(:black), do: :white
end
