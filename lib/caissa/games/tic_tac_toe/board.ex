defmodule Caissa.Games.TicTacToe.Board do
  @moduledoc false

  use CaissaWeb.GameBoard

  @impl true
  def seats do
    [
      {"×", "bg-indigo-500/15 text-indigo-600 dark:text-indigo-400", "先攻 (×)"},
      {"○", "bg-rose-500/15 text-rose-500 dark:text-rose-400", "後攻 (○)"}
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
    <div
      id="tic-tac-toe-board"
      class="grid grid-cols-3 grid-rows-3 gap-3 sm:gap-4 w-full max-w-[340px] aspect-square p-3 sm:p-4 rounded-2xl bg-slate-100 dark:bg-slate-950/90 border border-slate-200 dark:border-slate-800 shadow-inner"
    >
      <%= for pos <- 0..8 do %>
        <% mark = @game.board[pos] %>
        <% can_click = @can_act? and is_nil(mark) %>
        <% is_win = pos in (@game.winning_line || []) %>
        <% is_last = @game.last_move == pos %>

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
end
