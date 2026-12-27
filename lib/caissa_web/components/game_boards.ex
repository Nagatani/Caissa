defmodule CaissaWeb.GameBoards do
  @moduledoc """
  Modular LiveView board components for each supported Caissa game.

  All board grids enforce `grid-rows-*` and `aspect-square min-h-0 overflow-hidden`
  on every cell so glyphs never stretch rows vertically.
  """

  use CaissaWeb, :html

  alias Caissa.Games
  alias Caissa.Games.{Chess, ColorReversi, ConnectFour, NumberPick, Reversi, TicTacToe}
  alias CaissaWeb.GamePresentation

  attr :room, :map, required: true
  attr :player_id, :string, default: nil
  attr :role_mode, :atom, required: true
  attr :selected_square, :integer, default: nil
  attr :promotion_square, :integer, default: nil

  def board(assigns) do
    ~H"""
    <%= case @room.game_module do %>
      <% TicTacToe -> %>
        <.tic_tac_toe_board room={@room} player_id={@player_id} role_mode={@role_mode} />
      <% Reversi -> %>
        <.reversi_board room={@room} player_id={@player_id} role_mode={@role_mode} />
      <% Chess -> %>
        <.chess_board
          room={@room}
          player_id={@player_id}
          role_mode={@role_mode}
          selected_square={@selected_square}
          promotion_square={@promotion_square}
        />
      <% ConnectFour -> %>
        <.connect_four_board room={@room} player_id={@player_id} role_mode={@role_mode} />
      <% ColorReversi -> %>
        <.color_reversi_board room={@room} player_id={@player_id} role_mode={@role_mode} />
      <% NumberPick -> %>
        <.number_pick_board room={@room} player_id={@player_id} role_mode={@role_mode} />
      <% _ -> %>
        <div
          id="unsupported-board-fallback"
          class="w-full rounded-xl border border-dashed border-slate-300 dark:border-slate-700 bg-slate-50 dark:bg-slate-950/60 p-8 text-center text-sm text-slate-600 dark:text-slate-400"
        >
          このゲームの LiveView 専用盤面はまだ実装されていません（外部フロントエンド / WebSocket API からは利用できます）。
        </div>
    <% end %>
    """
  end

  # --- Tic-Tac-Toe (3x3) ---

  attr :room, :map, required: true
  attr :player_id, :string, default: nil
  attr :role_mode, :atom, required: true

  def tic_tac_toe_board(assigns) do
    ~H"""
    <div
      id="tic-tac-toe-board"
      class="grid grid-cols-3 grid-rows-3 gap-3 sm:gap-4 w-full max-w-[340px] aspect-square p-3 sm:p-4 rounded-2xl bg-slate-100 dark:bg-slate-950/90 border border-slate-200 dark:border-slate-800 shadow-inner"
    >
      <%= for pos <- 0..8 do %>
        <% mark = cell_value(@room, pos) %>
        <% can_click = @role_mode == :player and my_turn?(@room, @player_id) and is_nil(mark) %>
        <% is_win = winning_cell?(@room, pos) %>
        <% is_last = last_move_cell?(@room, pos) %>

        <button
          id={"cell-#{pos}"}
          type="button"
          phx-click={if(can_click, do: act(%{type: "place", position: pos}))}
          disabled={!can_click}
          aria-label={"マス #{pos + 1}"}
          class={[
            "relative aspect-square w-full h-full min-h-0 overflow-hidden flex items-center justify-center rounded-xl text-5xl sm:text-6xl font-black leading-none select-none transition-all duration-150",
            if(is_win,
              do:
                "bg-emerald-500/20 border-2 border-emerald-500 shadow-md shadow-emerald-500/20 scale-[1.02]",
              else:
                "bg-white dark:bg-slate-900 border border-slate-200 dark:border-slate-800 shadow-sm"
            ),
            can_click &&
              "cursor-pointer hover:border-indigo-400 dark:hover:border-indigo-500 hover:bg-indigo-50/50 dark:hover:bg-indigo-950/40 active:scale-95",
            !can_click && "cursor-default",
            is_last && !is_win && "ring-2 ring-indigo-500/40"
          ]}
        >
          <%= cond do %>
            <% mark == :x -> %>
              <span class="block text-indigo-600 dark:text-indigo-400 leading-none">×</span>
            <% mark == :o -> %>
              <span class="block text-rose-500 dark:text-rose-400 leading-none">○</span>
            <% true -> %>
              <span class="sr-only">空</span>
          <% end %>
        </button>
      <% end %>
    </div>
    """
  end

  # --- Reversi (8x8) ---

  attr :room, :map, required: true
  attr :player_id, :string, default: nil
  attr :role_mode, :atom, required: true

  def reversi_board(assigns) do
    scores =
      if is_map(assigns.room.game_state) do
        assigns.room.game_state.scores
      else
        %{black: 2, white: 2}
      end

    valid_moves =
      if is_map(assigns.room.game_state) do
        MapSet.new(assigns.room.game_state.valid_moves)
      else
        MapSet.new()
      end

    last_flipped =
      if is_map(assigns.room.game_state) do
        MapSet.new(assigns.room.game_state.last_flipped)
      else
        MapSet.new()
      end

    passed_mark =
      if is_map(assigns.room.game_state), do: assigns.room.game_state.passed_mark, else: nil

    assigns =
      assigns
      |> assign(:scores, scores)
      |> assign(:valid_moves, valid_moves)
      |> assign(:last_flipped, last_flipped)
      |> assign(:passed_mark, passed_mark)

    ~H"""
    <div class="w-full flex flex-col items-center space-y-4">
      <%!-- Live Score Strip --%>
      <div
        id="reversi-scores"
        class="flex items-center justify-center gap-6 px-5 py-2.5 rounded-xl bg-slate-100 dark:bg-slate-950/80 border border-slate-200 dark:border-slate-800 text-sm font-bold"
      >
        <div class="flex items-center gap-2">
          <span class="size-4 rounded-full bg-slate-900 border border-slate-600 shadow-sm inline-block"></span>
          <span class="text-slate-700 dark:text-slate-300">黒</span>
          <span class="text-lg tabular-nums text-slate-900 dark:text-white">{@scores.black}</span>
        </div>
        <span class="text-slate-400">:</span>
        <div class="flex items-center gap-2">
          <span class="size-4 rounded-full bg-white border border-slate-300 shadow-sm inline-block"></span>
          <span class="text-slate-700 dark:text-slate-300">白</span>
          <span class="text-lg tabular-nums text-slate-900 dark:text-white">{@scores.white}</span>
        </div>
      </div>

      <%= if @passed_mark do %>
        <div
          id="reversi-pass-notice"
          class="text-xs font-semibold px-3 py-1 rounded-full bg-amber-500/15 text-amber-700 dark:text-amber-300"
        >
          {if(@passed_mark == :black, do: "黒", else: "白")}は打てる場所がないため自動パスされました
        </div>
      <% end %>

      <div
        id="reversi-board"
        class="grid grid-cols-8 grid-rows-8 gap-1 p-2 rounded-2xl bg-emerald-800 dark:bg-emerald-950 border-2 border-emerald-950/70 shadow-lg w-full max-w-[440px] aspect-square"
      >
        <%= for pos <- 0..63 do %>
          <% disc = cell_value(@room, pos) %>
          <% is_legal = MapSet.member?(@valid_moves, pos) %>
          <% can_click = @role_mode == :player and my_turn?(@room, @player_id) and is_legal %>
          <% is_last = last_move_cell?(@room, pos) %>
          <% is_flipped = MapSet.member?(@last_flipped, pos) %>

          <button
            id={"cell-#{pos}"}
            type="button"
            phx-click={if(can_click, do: act(%{type: "place", position: pos}))}
            disabled={!can_click}
            aria-label={"オセロマス #{pos + 1}"}
            class={[
              "group relative aspect-square w-full h-full min-h-0 overflow-hidden flex items-center justify-center rounded-md bg-emerald-600/90 dark:bg-emerald-800/90 transition-all duration-150",
              can_click && "cursor-pointer hover:bg-emerald-500/90 dark:hover:bg-emerald-700/90",
              !can_click && "cursor-default",
              is_last && "ring-2 ring-amber-400 ring-inset",
              is_flipped && !is_last && "ring-1 ring-emerald-200/70 ring-inset"
            ]}
          >
            <%= cond do %>
              <% disc == :black -> %>
                <span class="size-[78%] rounded-full bg-gradient-to-br from-slate-700 via-slate-900 to-black border border-slate-700 shadow-md block"></span>
              <% disc == :white -> %>
                <span class="size-[78%] rounded-full bg-gradient-to-br from-white via-slate-50 to-slate-200 border border-slate-300 shadow-md block"></span>
              <% can_click -> %>
                <span class="size-2.5 rounded-full bg-emerald-950/40 dark:bg-emerald-200/40 group-hover:scale-125 transition-transform block"></span>
              <% true -> %>
                <span class="sr-only">空</span>
            <% end %>
          </button>
        <% end %>
      </div>
    </div>
    """
  end

  # --- Chess (8x8) ---

  attr :room, :map, required: true
  attr :player_id, :string, default: nil
  attr :role_mode, :atom, required: true
  attr :selected_square, :integer, default: nil
  attr :promotion_square, :integer, default: nil

  def chess_board(assigns) do
    gs = assigns.room.game_state
    my_color = if is_map(gs), do: Map.get(gs.marks_by_player, assigns.player_id), else: nil
    flipped? = my_color == :black

    positions =
      if flipped? do
        Enum.to_list(63..0//-1)
      else
        Enum.to_list(0..63)
      end

    legal_moves = if is_map(gs), do: gs.legal_moves, else: %{}

    selected_targets =
      if assigns.selected_square != nil do
        MapSet.new(Map.get(legal_moves, assigns.selected_square, []))
      else
        MapSet.new()
      end

    in_check? = is_map(gs) and gs.in_check?

    checked_king_pos =
      if in_check? and is_map(gs) do
        Enum.find_value(gs.board, fn
          {pos, {c, :king}} when c == gs.checked_color -> pos
          _ -> nil
        end)
      else
        nil
      end

    {last_from, last_to} =
      case is_map(gs) && gs.last_move do
        {f, t} -> {f, t}
        _ -> {nil, nil}
      end

    captured = if is_map(gs), do: gs.captured, else: %{white: [], black: []}

    assigns =
      assigns
      |> assign(:positions, positions)
      |> assign(:legal_moves, legal_moves)
      |> assign(:selected_targets, selected_targets)
      |> assign(:in_check?, in_check?)
      |> assign(:checked_king_pos, checked_king_pos)
      |> assign(:last_from, last_from)
      |> assign(:last_to, last_to)
      |> assign(:captured, captured)
      |> assign(:end_reason, chess_end_reason(gs))
      |> assign(:my_color, my_color)

    ~H"""
    <div class="w-full flex flex-col items-center space-y-3">
      <p
        :if={@end_reason}
        id="chess-end-reason"
        class="text-sm font-semibold text-slate-700 dark:text-slate-300"
      >
        {@end_reason}
      </p>

      <div
        :if={@promotion_square}
        id="chess-promotion"
        role="group"
        aria-label="昇格する駒"
        class="flex items-center gap-2 rounded-xl border border-indigo-500/40 bg-indigo-50 dark:bg-indigo-950/60 px-3 py-2"
      >
        <span class="text-sm font-semibold text-slate-800 dark:text-slate-100">昇格する駒</span>
        <button
          :for={{piece, label} <- [queen: "クイーン", rook: "ルーク", bishop: "ビショップ", knight: "ナイト"]}
          id={"promote-#{piece}"}
          type="button"
          phx-click={
            act(%{type: "move", from: @selected_square, to: @promotion_square, promotion: piece})
          }
          aria-label={label}
          title={label}
          class="size-11 cursor-pointer rounded-lg border border-slate-300 bg-white text-3xl leading-none text-slate-900 transition-colors hover:border-indigo-500 hover:bg-indigo-100"
        >
          {chess_glyph({@my_color, piece})}
        </button>
      </div>

      <%= if @in_check? and @room.status == :playing do %>
        <div
          id="chess-check-banner"
          class="inline-flex items-center gap-1.5 px-3 py-1 rounded-full text-xs font-bold bg-rose-500/15 text-rose-700 dark:text-rose-300 ring-1 ring-inset ring-rose-500/30"
        >
          <.icon name="hero-exclamation-triangle-solid" class="size-3.5" />
          <span>チェック（王手）！</span>
        </div>
      <% end %>

      <div
        id="chess-board"
        class="grid grid-cols-8 grid-rows-8 w-full max-w-[460px] aspect-square rounded-xl overflow-hidden border-2 border-slate-300 dark:border-slate-700 shadow-lg"
      >
        <%= for pos <- @positions do %>
          <% row = div(pos, 8) %>
          <% col = rem(pos, 8) %>
          <% light_sq = rem(row + col, 2) == 0 %>
          <% piece = cell_value(@room, pos) %>
          <% is_turn = @role_mode == :player and my_turn?(@room, @player_id) %>
          <% is_selected = @selected_square == pos %>
          <% is_target = MapSet.member?(@selected_targets, pos) %>
          <% is_selectable_piece = is_turn and Map.has_key?(@legal_moves, pos) %>
          <% can_click = is_turn and (is_target or is_selectable_piece or is_selected) %>
          <% is_last = pos == @last_from or pos == @last_to %>
          <% is_checked_king = pos == @checked_king_pos %>

          <button
            id={"cell-#{pos}"}
            type="button"
            phx-click={if(can_click, do: "select_square")}
            phx-value-pos={pos}
            disabled={!can_click}
            aria-label={"チェスマス #{chess_coord(pos)}"}
            class={[
              "relative aspect-square w-full h-full min-h-0 overflow-hidden flex items-center justify-center select-none transition-colors",
              cond do
                is_checked_king -> "bg-rose-500/75 dark:bg-rose-600/80"
                is_selected -> "bg-indigo-400/85 dark:bg-indigo-600/85"
                is_last and light_sq -> "bg-amber-200 dark:bg-amber-700/70"
                is_last and !light_sq -> "bg-amber-300/90 dark:bg-amber-800/80"
                light_sq -> "bg-stone-100 dark:bg-slate-700"
                true -> "bg-stone-400/80 dark:bg-slate-800"
              end,
              can_click && "cursor-pointer",
              !can_click && "cursor-default"
            ]}
          >
            <%= if piece do %>
              <span class={[
                "text-3xl sm:text-4xl leading-none block drop-shadow-sm",
                if(elem(piece, 0) == :white,
                  do: "text-white [text-shadow:0_1px_2px_rgba(15,23,42,0.85)]",
                  else: "text-slate-950 [text-shadow:0_1px_1px_rgba(255,255,255,0.45)]"
                )
              ]}>
                {chess_glyph(piece)}
              </span>
            <% else %>
              <span class="sr-only">{chess_coord(pos)}</span>
            <% end %>

            <%= if is_target do %>
              <span class={[
                "pointer-events-none absolute rounded-full",
                if(piece,
                  do: "inset-1 border-[3px] border-indigo-600/80 dark:border-indigo-300/80",
                  else: "size-3 bg-indigo-600/60 dark:bg-indigo-300/70"
                )
              ]}></span>
            <% end %>
          </button>
        <% end %>
      </div>

      <%!-- Captured Pieces Strip --%>
      <%= if @captured.white != [] or @captured.black != [] do %>
        <div
          id="chess-captured"
          class="w-full max-w-[460px] flex flex-wrap justify-between gap-2 text-xs text-slate-600 dark:text-slate-400 px-1"
        >
          <div class="flex items-center gap-1">
            <span class="font-semibold">白の獲得:</span>
            <span class="text-base leading-none tracking-tight">
              {Enum.map_join(@captured.white, "", &chess_glyph({:black, &1}))}
            </span>
          </div>
          <div class="flex items-center gap-1">
            <span class="font-semibold">黒の獲得:</span>
            <span class="text-base leading-none tracking-tight">
              {Enum.map_join(@captured.black, "", &chess_glyph({:white, &1}))}
            </span>
          </div>
        </div>
      <% end %>
    </div>
    """
  end

  defp chess_end_reason(%{end_reason: reason}) do
    case reason do
      :checkmate -> "チェックメイト"
      :stalemate -> "ステイルメイト（動かせる駒がない）"
      :insufficient_material -> "駒不足（詰ませられない）"
      :threefold_repetition -> "千日手（同じ局面が3回）"
      :fifty_move_rule -> "50手ルール（駒を取らず、ポーンも動かない手が50手続いた）"
      _ -> nil
    end
  end

  defp chess_end_reason(_game_state), do: nil

  # --- Connect Four (7x6) ---

  attr :room, :map, required: true
  attr :player_id, :string, default: nil
  attr :role_mode, :atom, required: true

  def connect_four_board(assigns) do
    last_index =
      case is_map(assigns.room.game_state) && assigns.room.game_state.last_move do
        %{index: idx} -> idx
        _ -> nil
      end

    assigns = assign(assigns, :last_index, last_index)

    ~H"""
    <div class="w-full flex flex-col items-center space-y-3">
      <div
        id="connect-four-board"
        class="grid grid-cols-7 grid-rows-6 gap-2 p-3 rounded-2xl bg-blue-700 dark:bg-blue-900 border-2 border-blue-900/70 shadow-lg w-full max-w-[440px] aspect-[7/6]"
      >
        <%= for pos <- 0..41 do %>
          <% col = rem(pos, 7) %>
          <% disc = cell_value(@room, pos) %>
          <% col_open = is_nil(cell_value(@room, col)) %>
          <% can_click = @role_mode == :player and my_turn?(@room, @player_id) and col_open %>
          <% is_win = winning_cell?(@room, pos) %>
          <% is_last = @last_index == pos %>

          <button
            id={"cell-#{pos}"}
            type="button"
            phx-click={if(can_click, do: act(%{type: "drop", column: col}))}
            disabled={!can_click}
            aria-label={"列 #{col + 1}"}
            class={[
              "relative aspect-square w-full h-full min-h-0 overflow-hidden flex items-center justify-center rounded-full bg-slate-100 dark:bg-slate-950 shadow-inner transition-all duration-150",
              can_click && "cursor-pointer hover:ring-2 hover:ring-blue-300",
              !can_click && "cursor-default",
              is_win && "ring-[3px] ring-emerald-400 scale-[1.04]",
              is_last && !is_win && "ring-2 ring-white/80"
            ]}
          >
            <%= cond do %>
              <% disc == :red -> %>
                <span class="size-[86%] rounded-full bg-gradient-to-br from-rose-400 via-rose-500 to-rose-700 shadow-md block"></span>
              <% disc == :yellow -> %>
                <span class="size-[86%] rounded-full bg-gradient-to-br from-amber-300 via-amber-400 to-amber-500 shadow-md block"></span>
              <% true -> %>
                <span class="sr-only">空</span>
            <% end %>
          </button>
        <% end %>
      </div>
    </div>
    """
  end

  # --- Color Reversi (8x8, 2-4 players) ---

  attr :room, :map, required: true
  attr :player_id, :string, default: nil
  attr :role_mode, :atom, required: true

  def color_reversi_board(assigns) do
    game = assigns.room.game_state

    # Marks follow the join order, which is also the seat order
    seats =
      for {mark, index} <- Enum.with_index([:red, :blue, :green, :yellow]), into: %{} do
        {mark, GamePresentation.seat(ColorReversi, index)}
      end

    assigns =
      assign(assigns,
        game: game,
        seats: seats,
        my_turn?: assigns.role_mode == :player and my_turn?(assigns.room, assigns.player_id),
        valid_moves: MapSet.new(if(game, do: game.valid_moves, else: [])),
        flipped: MapSet.new(if(game, do: game.last_flipped, else: []))
      )

    ~H"""
    <div class="w-full flex flex-col items-center space-y-4">
      <ul :if={@game} id="color-reversi-scores" class="flex flex-wrap justify-center gap-2">
        <li
          :for={player <- @room.players}
          :if={mark = @game.marks_by_player[player.id]}
          class={[
            "flex items-center gap-2 rounded-lg border px-3 py-1.5 text-sm text-slate-700 dark:text-slate-200",
            if(@game.current_turn == player.id,
              do: "border-indigo-500 bg-indigo-50 dark:bg-indigo-950/40",
              else: "border-slate-200 dark:border-slate-800"
            ),
            player.presence == :left && "opacity-60"
          ]}
        >
          <span class={[
            "size-5 rounded flex items-center justify-center text-xs leading-none",
            @seats[mark].class
          ]}>
            {@seats[mark].symbol}
          </span>
          <span class="max-w-24 truncate">{player.name}</span>
          <span class="font-bold tabular-nums">{@game.scores[mark]}</span>
        </li>
      </ul>

      <p
        :if={@game && @game.skipped_player}
        id="color-reversi-skipped"
        class="text-xs font-semibold text-amber-700 dark:text-amber-300"
      >
        時間切れのため、{skipped_name(@room)} さんの番を飛ばしました
      </p>

      <div
        id="color-reversi-board"
        class="grid grid-cols-8 grid-rows-8 gap-1 p-2 rounded-2xl bg-slate-300 dark:bg-slate-950 border border-slate-400/60 dark:border-slate-700 w-full max-w-[460px] aspect-square"
      >
        <%= for pos <- 0..63 do %>
          <% mark = cell_value(@room, pos) %>
          <% can_click = @my_turn? and MapSet.member?(@valid_moves, pos) %>
          <button
            id={"cell-#{pos}"}
            type="button"
            phx-click={if(can_click, do: act(%{type: "place", position: pos}))}
            disabled={!can_click}
            aria-label={"#{div(pos, 8) + 1}行#{rem(pos, 8) + 1}列 #{color_label(@seats, mark)}"}
            class={[
              "group relative aspect-square w-full h-full min-h-0 overflow-hidden flex items-center justify-center rounded-md bg-slate-50 dark:bg-slate-800 transition-colors",
              if(can_click,
                do: "cursor-pointer hover:bg-indigo-100 dark:hover:bg-indigo-900",
                else: "cursor-default"
              )
            ]}
          >
            <%= cond do %>
              <% mark == :neutral -> %>
                <span class="size-[82%] rounded-md bg-slate-400 dark:bg-slate-600"></span>
              <% mark -> %>
                <span class={[
                  "size-[82%] rounded-md flex items-center justify-center text-base sm:text-lg leading-none",
                  @seats[mark].class,
                  @game.last_move == pos &&
                    "ring-2 ring-slate-900 dark:ring-white ring-offset-1 ring-offset-slate-50 dark:ring-offset-slate-800",
                  MapSet.member?(@flipped, pos) && "ring-1 ring-slate-900/50 dark:ring-white/60"
                ]}>
                  {@seats[mark].symbol}
                </span>
              <% can_click -> %>
                <span class="size-2.5 rounded-full bg-indigo-500/60 group-hover:scale-125 transition-transform motion-reduce:transition-none"></span>
              <% true -> %>
            <% end %>
          </button>
        <% end %>
      </div>
    </div>
    """
  end

  defp skipped_name(room) do
    Enum.find_value(room.players, "プレイヤー", &(&1.id == room.game_state.skipped_player && &1.name))
  end

  defp color_label(_seats, nil), do: "空"
  defp color_label(_seats, :neutral), do: "中立"
  defp color_label(seats, mark), do: seats[mark].label

  # --- Number Pick (simultaneous, 3-6 players) ---

  attr :room, :map, required: true
  attr :player_id, :string, default: nil
  attr :role_mode, :atom, required: true

  def number_pick_board(assigns) do
    assigns =
      assign(assigns,
        game: assigns.room.game_state,
        can_pick?: assigns.role_mode == :player and my_turn?(assigns.room, assigns.player_id)
      )

    ~H"""
    <div id="number-pick-board" class="w-full max-w-[460px] space-y-6">
      <div class="space-y-1 text-center">
        <p :if={@game} id="number-pick-round" class="text-lg font-bold text-slate-900 dark:text-white">
          第{@game.round}回 / 全{@game.rounds}回
        </p>
        <p class="text-sm text-slate-600 dark:text-slate-400">
          誰ともかぶらなければ、選んだ数字がそのまま得点になります
        </p>
      </div>

      <div :if={@game} class="flex flex-wrap justify-center gap-2.5">
        <button
          :for={number <- 1..@game.max_number}
          id={"pick-#{number}"}
          type="button"
          phx-click={if(@can_pick?, do: act(%{type: "pick", number: number}))}
          disabled={!@can_pick?}
          aria-pressed={to_string(@game.picks[@player_id] == number)}
          class={[
            "size-14 rounded-xl border text-xl font-bold tabular-nums transition-colors",
            cond do
              @game.picks[@player_id] == number ->
                "border-indigo-600 bg-indigo-600 text-white"

              @can_pick? ->
                "cursor-pointer border-slate-300 dark:border-slate-700 bg-white dark:bg-slate-800 text-slate-900 dark:text-white hover:border-indigo-500 hover:bg-indigo-50 dark:hover:bg-indigo-950"

              true ->
                "border-slate-200 dark:border-slate-800 bg-slate-100 dark:bg-slate-900 text-slate-400 dark:text-slate-600"
            end
          ]}
        >
          {number}
        </button>
      </div>

      <table :if={@game} id="number-pick-scores" class="w-full text-sm">
        <thead class="text-xs text-slate-500 dark:text-slate-400">
          <tr>
            <th scope="col" class="py-2 text-left font-medium">プレイヤー</th>
            <th scope="col" class="py-2 text-center font-medium">今回の数字</th>
            <th scope="col" class="py-2 text-right font-medium">合計</th>
          </tr>
        </thead>
        <tbody class="divide-y divide-slate-200 dark:divide-slate-800 border-t border-slate-200 dark:border-slate-800 text-slate-800 dark:text-slate-100">
          <tr
            :for={player <- @room.players}
            :if={score = @game.scores[player.id]}
            class={player.id not in @game.order && "opacity-60"}
          >
            <td class="py-2.5 max-w-40 truncate">{player.name}</td>
            <td class="py-2.5 text-center">{pick_label(@game, player.id)}</td>
            <td class="py-2.5 text-right font-bold tabular-nums">
              <span
                :if={gain = @game.gains[player.id]}
                class={[
                  "mr-2 text-xs",
                  if(gain > 0,
                    do: "text-emerald-700 dark:text-emerald-400",
                    else: "text-slate-500 dark:text-slate-400"
                  )
                ]}
              >
                +{gain}
              </span>
              {score}
            </td>
          </tr>
        </tbody>
      </table>
    </div>
    """
  end

  defp pick_label(game, player_id) do
    case game.picks[player_id] do
      :hidden -> "選択済み"
      nil -> if(game.phase == :picking and player_id in game.order, do: "考え中", else: "なし")
      number -> number
    end
  end

  # Helpers

  # Sends a JSON payload to the game's parse_action/1, like an external client would
  defp act(payload), do: JS.push("game_action", value: payload)

  defp my_turn?(room, player_id), do: player_id in Games.active_players(room)

  defp cell_value(room, pos) do
    if is_map(room.game_state) do
      Map.get(room.game_state.board, pos)
    else
      nil
    end
  end

  defp winning_cell?(room, pos) do
    is_map(room.game_state) and
      is_list(Map.get(room.game_state, :winning_line)) and
      pos in room.game_state.winning_line
  end

  defp last_move_cell?(room, pos) do
    is_map(room.game_state) and room.game_state.last_move == pos
  end

  defp chess_coord(pos) do
    file = <<?a + rem(pos, 8)>>
    rank = 8 - div(pos, 8)
    "#{file}#{rank}"
  end

  defp chess_glyph({:white, :king}), do: "♔"
  defp chess_glyph({:white, :queen}), do: "♕"
  defp chess_glyph({:white, :rook}), do: "♖"
  defp chess_glyph({:white, :bishop}), do: "♗"
  defp chess_glyph({:white, :knight}), do: "♘"
  defp chess_glyph({:white, :pawn}), do: "♙"
  defp chess_glyph({:black, :king}), do: "♚"
  defp chess_glyph({:black, :queen}), do: "♛"
  defp chess_glyph({:black, :rook}), do: "♜"
  defp chess_glyph({:black, :bishop}), do: "♝"
  defp chess_glyph({:black, :knight}), do: "♞"
  defp chess_glyph({:black, :pawn}), do: "♟"
end
