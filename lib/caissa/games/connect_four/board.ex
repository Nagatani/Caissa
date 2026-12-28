defmodule Caissa.Games.ConnectFour.Board do
  @moduledoc false

  use CaissaWeb.GameBoard

  @impl true
  def seats do
    [
      {"●", "caissa-red", "先攻 (赤)"},
      {"●", "caissa-yellow", "後攻 (黄)"}
    ]
  end

  @impl true
  def error_messages do
    %{
      column_full: "その列はいっぱいです。別の列を選んでください。"
    }
  end

  @impl true
  def board(assigns) do
    assigns = assign(assigns, :last_index, assigns.game.last_move && assigns.game.last_move.index)

    ~H"""
    <div id="connect-four-board" class="board">
      <button
        :for={pos <- 0..41}
        id={"cell-#{pos}"}
        type="button"
        phx-click={act(%{type: "drop", column: rem(pos, 7)})}
        disabled={!@can_act? or @game.board[rem(pos, 7)] != nil}
        aria-label={"列 #{rem(pos, 7) + 1}"}
        class={[
          "cell",
          @last_index == pos && "last",
          pos in (@game.winning_line || []) && "win"
        ]}
      >
        <span :if={disc = @game.board[pos]} class={["disc", disc]}></span>
      </button>
    </div>
    """
  end
end
