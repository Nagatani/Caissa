defmodule Caissa.Games.ConnectFour.Board do
  @moduledoc false

  use CaissaWeb.GameBoard

  @impl true
  def seats do
    [
      {"●", "bg-rose-500 text-white", "先攻 (赤)"},
      {"●", "bg-amber-400 text-slate-900", "後攻 (黄)"}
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
    <div class="w-full flex flex-col items-center space-y-3">
      <div
        id="connect-four-board"
        class="grid grid-cols-7 grid-rows-6 gap-2 p-3 rounded-2xl bg-blue-700 dark:bg-blue-900 border-2 border-blue-900/70 shadow-lg w-full max-w-[440px] aspect-[7/6]"
      >
        <%= for pos <- 0..41 do %>
          <% col = rem(pos, 7) %>
          <% disc = @game.board[pos] %>
          <% col_open = is_nil(@game.board[col]) %>
          <% can_click = @can_act? and col_open %>
          <% is_win = pos in (@game.winning_line || []) %>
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
end
