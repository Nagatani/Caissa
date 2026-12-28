defmodule Caissa.Games.Chess.Board do
  @moduledoc false

  use CaissaWeb.GameBoard

  alias Caissa.Games.Chess

  @impl true
  def seats do
    [
      {"♔", "caissa-white", "先攻 (白)"},
      {"♚", "caissa-black", "後攻 (黒)"}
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
    <div class="layout">
      <p :if={@end_reason} id="chess-end-reason" class="end-reason">{@end_reason}</p>

      <div
        :if={@promote_to}
        id="chess-promotion"
        role="group"
        aria-label="昇格する駒"
        class="promotion"
      >
        昇格する駒
        <button
          :for={{piece, label} <- [queen: "クイーン", rook: "ルーク", bishop: "ビショップ", knight: "ナイト"]}
          id={"promote-#{piece}"}
          type="button"
          phx-click={act(%{type: "move", from: @selected, to: @promote_to, promotion: piece})}
          aria-label={label}
          title={label}
        >
          {chess_glyph({@my_color, piece})}
        </button>
      </div>

      <p
        :if={@game.in_check? and @room.status == :playing}
        id="chess-check-banner"
        class="caissa-badge"
        data-tone="danger"
      >
        <.icon name="exclamation-triangle" /> チェック（王手）！
      </p>

      <div id="chess-board" class="board">
        <%= for pos <- @positions do %>
          <% piece = @game.board[pos] %>
          <% target? = pos in @targets %>
          <% can_click = @can_act? and (target? or Map.has_key?(@game.legal_moves, pos)) %>
          <button
            id={"cell-#{pos}"}
            type="button"
            phx-click={if(can_click, do: click(assigns, pos))}
            disabled={!can_click}
            aria-label={"チェスマス #{chess_coord(pos)}"}
            class={[
              "square",
              rem(div(pos, 8) + rem(pos, 8), 2) == 0 && "light",
              pos in [@last_from, @last_to] && "last",
              @selected == pos && "selected",
              @checked_king_pos == pos && "checked",
              target? && "target"
            ]}
          >
            <span :if={piece} class={["piece", elem(piece, 0)]}>{chess_glyph(piece)}</span>
          </button>
        <% end %>
      </div>

      <div
        :if={@game.captured.white != [] or @game.captured.black != []}
        id="chess-captured"
        class="captured"
      >
        <p>
          白の獲得: <span>{Enum.map_join(@game.captured.white, "", &chess_glyph({:black, &1}))}</span>
        </p>
        <p>
          黒の獲得: <span>{Enum.map_join(@game.captured.black, "", &chess_glyph({:white, &1}))}</span>
        </p>
      </div>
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
