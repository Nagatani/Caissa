defmodule Caissa.Games.ColorReversi.Board do
  @moduledoc false

  use CaissaWeb.GameBoard

  @impl true
  def seats do
    [
      {"●", "bg-rose-600 text-white", "赤"},
      {"▲", "bg-blue-600 text-white", "青"},
      {"■", "bg-emerald-600 text-white", "緑"},
      {"◆", "bg-amber-400 text-slate-900", "黄"}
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
    <div class="w-full flex flex-col items-center space-y-4">
      <ul id="color-reversi-scores" class="flex flex-wrap justify-center gap-2">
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
            elem(@seats[mark], 1)
          ]}>
            {elem(@seats[mark], 0)}
          </span>
          <span class="max-w-24 truncate">{player.name}</span>
          <span class="font-bold tabular-nums">{@game.scores[mark]}</span>
        </li>
      </ul>

      <p
        :if={@game.skipped_player}
        id="color-reversi-skipped"
        class="text-xs font-semibold text-amber-700 dark:text-amber-300"
      >
        時間切れのため、{player_name(@room, @game.skipped_player)} さんの番を飛ばしました
      </p>

      <div
        id="color-reversi-board"
        class="grid grid-cols-8 grid-rows-8 gap-1 p-2 rounded-2xl bg-slate-300 dark:bg-slate-950 border border-slate-400/60 dark:border-slate-700 w-full max-w-[460px] aspect-square"
      >
        <%= for pos <- 0..63 do %>
          <% mark = @game.board[pos] %>
          <% can_click = @can_act? and MapSet.member?(@valid_moves, pos) %>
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
                  elem(@seats[mark], 1),
                  @game.last_move == pos &&
                    "ring-2 ring-slate-900 dark:ring-white ring-offset-1 ring-offset-slate-50 dark:ring-offset-slate-800",
                  MapSet.member?(@flipped, pos) && "ring-1 ring-slate-900/50 dark:ring-white/60"
                ]}>
                  {elem(@seats[mark], 0)}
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

  defp color_label(_seats, nil), do: "空"
  defp color_label(_seats, :neutral), do: "中立"
  defp color_label(seats, mark), do: elem(seats[mark], 2)
end
