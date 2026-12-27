defmodule Caissa.Games.Chess.Board do
  @moduledoc false

  use CaissaWeb.GameBoard

  alias Caissa.Games.Chess

  @impl true
  def seats do
    [
      {"♔", "bg-stone-200 text-slate-900 dark:bg-slate-200 dark:text-slate-900", "先攻 (白)"},
      {"♚", "bg-slate-800 text-white dark:bg-slate-950 dark:text-white", "後攻 (黒)"}
    ]
  end

  @impl true
  def error_messages do
    %{
      invalid_promotion: "その駒には昇格できません。"
    }
  end

  @impl true
  def board(assigns) do
    game = assigns.game
    my_color = game.marks_by_player[assigns.player_id]
    selected = assigns.ui["selected"]
    targets = Map.get(game.legal_moves, selected, [])
    {last_from, last_to} = game.last_move || {nil, nil}

    checked_king =
      Enum.find_value(game.board, fn {pos, piece} ->
        if game.checked_color && piece == {game.checked_color, :king}, do: pos
      end)

    assigns =
      assign(assigns,
        # Black sees the board from the other side
        positions: if(my_color == :black, do: 63..0//-1, else: 0..63),
        my_color: my_color,
        selected: selected,
        targets: targets,
        promote_to: if(assigns.ui["promote_to"] in targets, do: assigns.ui["promote_to"]),
        checked_king_pos: checked_king,
        last_from: last_from,
        last_to: last_to,
        end_reason: end_reason(game.end_reason)
      )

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
        :if={@promote_to}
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
          phx-click={act(%{type: "move", from: @selected, to: @promote_to, promotion: piece})}
          aria-label={label}
          title={label}
          class="size-11 cursor-pointer rounded-lg border border-slate-300 bg-white text-3xl leading-none text-slate-900 transition-colors hover:border-indigo-500 hover:bg-indigo-100"
        >
          {chess_glyph({@my_color, piece})}
        </button>
      </div>

      <%= if @game.in_check? and @room.status == :playing do %>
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
          <% piece = @game.board[pos] %>
          <% is_selected = @selected == pos %>
          <% is_target = pos in @targets %>
          <% is_selectable_piece = @can_act? and Map.has_key?(@game.legal_moves, pos) %>
          <% can_click = @can_act? and (is_target or is_selectable_piece or is_selected) %>
          <% is_last = pos == @last_from or pos == @last_to %>
          <% is_checked_king = pos == @checked_king_pos %>

          <button
            id={"cell-#{pos}"}
            type="button"
            phx-click={if(can_click, do: click(assigns, pos))}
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
      <%= if @game.captured.white != [] or @game.captured.black != [] do %>
        <div
          id="chess-captured"
          class="w-full max-w-[460px] flex flex-wrap justify-between gap-2 text-xs text-slate-600 dark:text-slate-400 px-1"
        >
          <div class="flex items-center gap-1">
            <span class="font-semibold">白の獲得:</span>
            <span class="text-base leading-none tracking-tight">
              {Enum.map_join(@game.captured.white, "", &chess_glyph({:black, &1}))}
            </span>
          </div>
          <div class="flex items-center gap-1">
            <span class="font-semibold">黒の獲得:</span>
            <span class="text-base leading-none tracking-tight">
              {Enum.map_join(@game.captured.black, "", &chess_glyph({:white, &1}))}
            </span>
          </div>
        </div>
      <% end %>
    </div>
    """
  end

  # Clicks select a piece, then a target square, and for promotions a new piece
  defp click(%{selected: selected} = assigns, pos) do
    cond do
      pos in assigns.targets and Chess.promotion?(assigns.game.board, selected, pos) ->
        set_ui(%{selected: selected, promote_to: pos})

      pos in assigns.targets ->
        act(%{type: "move", from: selected, to: pos})

      pos == selected ->
        set_ui(%{})

      true ->
        set_ui(%{selected: pos})
    end
  end

  defp end_reason(reason) do
    case reason do
      :checkmate -> "チェックメイト"
      :stalemate -> "ステイルメイト（動かせる駒がない）"
      :insufficient_material -> "駒不足（詰ませられない）"
      :threefold_repetition -> "千日手（同じ局面が3回）"
      :fifty_move_rule -> "50手ルール（駒を取らず、ポーンも動かない手が50手続いた）"
      _ -> nil
    end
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
