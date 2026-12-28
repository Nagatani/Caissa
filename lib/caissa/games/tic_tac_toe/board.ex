defmodule Caissa.Games.TicTacToe.Board do
  @moduledoc false

  use CaissaWeb.GameBoard

  @impl true
  def seats do
    [
      {"×", "x-seat", "先攻 (×)"},
      {"○", "o-seat", "後攻 (○)"}
    ]
  end

  @impl true
  def error_messages do
    %{
      cell_already_taken: "そのマスにはすでに駒が置かれています。"
    }
  end

  @impl true
  def board(assigns) do
    ~H"""
    <div id="tic-tac-toe-board" class="board">
      <button
        :for={pos <- 0..8}
        id={"cell-#{pos}"}
        type="button"
        phx-click={act(%{type: "place", position: pos})}
        disabled={!@can_act? or @game.board[pos] != nil}
        aria-label={"マス #{pos + 1}"}
        class={[
          "cell",
          @game.board[pos],
          @game.last_move == pos && "last",
          pos in (@game.winning_line || []) && "win"
        ]}
      >
        {symbol(@game.board[pos])}
      </button>
    </div>
    """
  end

  defp symbol(:x), do: "×"
  defp symbol(:o), do: "○"
  defp symbol(nil), do: nil
end
