defmodule Caissa.Games.Reversi.Board do
  @moduledoc false

  use CaissaWeb.GameBoard

  @impl true
  def seats do
    [
      {"●", "bg-slate-900 text-white", "先攻 (黒)"},
      {"○", "bg-white text-slate-900 border border-slate-300", "後攻 (白)"}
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
    <div class="w-full flex flex-col items-center space-y-4">
      <%!-- Live Score Strip --%>
      <div
        id="reversi-scores"
        class="flex items-center justify-center gap-6 px-5 py-2.5 rounded-xl bg-slate-100 dark:bg-slate-950/80 border border-slate-200 dark:border-slate-800 text-sm font-bold"
      >
        <div class="flex items-center gap-2">
          <span class="size-4 rounded-full bg-slate-900 border border-slate-600 shadow-sm inline-block"></span>
          <span class="text-slate-700 dark:text-slate-300">黒</span>
          <span class="text-lg tabular-nums text-slate-900 dark:text-white">{@game.scores.black}</span>
        </div>
        <span class="text-slate-400">:</span>
        <div class="flex items-center gap-2">
          <span class="size-4 rounded-full bg-white border border-slate-300 shadow-sm inline-block"></span>
          <span class="text-slate-700 dark:text-slate-300">白</span>
          <span class="text-lg tabular-nums text-slate-900 dark:text-white">{@game.scores.white}</span>
        </div>
      </div>

      <%= if @game.passed_mark do %>
        <div
          id="reversi-pass-notice"
          class="text-xs font-semibold px-3 py-1 rounded-full bg-amber-500/15 text-amber-700 dark:text-amber-300"
        >
          {if(@game.passed_mark == :black, do: "黒", else: "白")}は打てる場所がないため自動パスされました
        </div>
      <% end %>

      <div
        id="reversi-board"
        class="grid grid-cols-8 grid-rows-8 gap-1 p-2 rounded-2xl bg-emerald-800 dark:bg-emerald-950 border-2 border-emerald-950/70 shadow-lg w-full max-w-[440px] aspect-square"
      >
        <%= for pos <- 0..63 do %>
          <% disc = @game.board[pos] %>
          <% is_legal = MapSet.member?(@valid_moves, pos) %>
          <% can_click = @can_act? and is_legal %>
          <% is_last = @game.last_move == pos %>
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
end
