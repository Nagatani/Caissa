defmodule Caissa.Games.Reversi.Board do
  @moduledoc false

  use CaissaWeb.GameBoard

  @impl true
  def seats do
    [
      {"●", "caissa-black", "先攻 (黒)"},
      {"○", "caissa-white", "後攻 (白)"}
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
    assigns =
      assign(assigns,
        valid_moves: MapSet.new(assigns.game.valid_moves),
        last_flipped: MapSet.new(assigns.game.last_flipped)
      )

    ~H"""
    <div class="layout">
      <ul id="reversi-scores" class="scores">
        <li><span class="disc black"></span> 黒 <strong>{@game.scores.black}</strong></li>
        <li><span class="disc white"></span> 白 <strong>{@game.scores.white}</strong></li>
      </ul>

      <p
        :if={@game.passed_mark}
        id="reversi-pass-notice"
        class="caissa-badge"
        data-tone="warning"
      >
        {if(@game.passed_mark == :black, do: "黒", else: "白")}は打てる場所がないため自動パスされました
      </p>

      <div id="reversi-board" class="board">
        <button
          :for={pos <- 0..63}
          id={"cell-#{pos}"}
          type="button"
          phx-click={act(%{type: "place", position: pos})}
          disabled={!@can_act? or pos not in @valid_moves}
          aria-label={"オセロマス #{pos + 1}"}
          class={["cell", pos in @last_flipped && "flipped", @game.last_move == pos && "last"]}
        >
          <%= cond do %>
            <% disc = @game.board[pos] -> %>
              <span class={["disc", disc]}></span>
            <% @can_act? and pos in @valid_moves -> %>
              <span class="hint"></span>
            <% true -> %>
          <% end %>
        </button>
      </div>
    </div>
    """
  end
end
