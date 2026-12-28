defmodule Caissa.Games.ColorReversi.Board do
  @moduledoc false

  use CaissaWeb.GameBoard

  @impl true
  def seats do
    [
      {"●", "caissa-red", "赤"},
      {"▲", "caissa-blue", "青"},
      {"■", "caissa-green", "緑"},
      {"◆", "caissa-yellow", "黄"}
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
        # Marks follow the join order, like the seats
        seats: [:red, :blue, :green, :yellow] |> Enum.zip(seats()) |> Map.new(),
        valid_moves: MapSet.new(assigns.game.valid_moves),
        flipped: MapSet.new(assigns.game.last_flipped)
      )

    ~H"""
    <div class="layout">
      <ul id="color-reversi-scores" class="scores">
        <li
          :for={player <- @room.players}
          :if={mark = @game.marks_by_player[player.id]}
          class={[
            @game.current_turn == player.id && "turn",
            player.presence == :left && "gone"
          ]}
        >
          <span class={["piece", elem(@seats[mark], 1)]}>{elem(@seats[mark], 0)}</span>
          <span class="name">{player.name}</span>
          <strong>{@game.scores[mark]}</strong>
        </li>
      </ul>

      <p :if={@game.skipped_player} id="color-reversi-skipped" class="skipped">
        時間切れのため、{player_name(@room, @game.skipped_player)} さんの番を飛ばしました
      </p>

      <div id="color-reversi-board" class="board">
        <button
          :for={pos <- 0..63}
          id={"cell-#{pos}"}
          type="button"
          phx-click={act(%{type: "place", position: pos})}
          disabled={!@can_act? or pos not in @valid_moves}
          aria-label={"#{div(pos, 8) + 1}行#{rem(pos, 8) + 1}列 #{color_label(@seats, @game.board[pos])}"}
          class="cell"
        >
          <%= case @game.board[pos] do %>
            <% :neutral -> %>
              <span class="piece blocked"></span>
            <% nil -> %>
              <span :if={@can_act? and pos in @valid_moves} class="hint"></span>
            <% mark -> %>
              <span class={[
                "piece",
                elem(@seats[mark], 1),
                pos in @flipped && "flipped",
                @game.last_move == pos && "last"
              ]}>
                {elem(@seats[mark], 0)}
              </span>
          <% end %>
        </button>
      </div>
    </div>
    """
  end

  defp color_label(_seats, nil), do: "空"
  defp color_label(_seats, :neutral), do: "中立"
  defp color_label(seats, mark), do: elem(seats[mark], 2)
end
