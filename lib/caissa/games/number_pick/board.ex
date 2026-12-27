defmodule Caissa.Games.NumberPick.Board do
  @moduledoc false

  use CaissaWeb.GameBoard

  @impl true
  def error_messages do
    %{
      already_picked: "この回の数字はもう選んでいます。",
      round_closed: "この回の受付は終わりました。"
    }
  end

  @impl true
  def board(assigns) do
    ~H"""
    <div id="number-pick-board" class="w-full max-w-[460px] space-y-6">
      <div class="space-y-1 text-center">
        <p id="number-pick-round" class="text-lg font-bold text-slate-900 dark:text-white">
          第{@game.round}回 / 全{@game.rounds}回
        </p>
        <p class="text-sm text-slate-600 dark:text-slate-400">
          誰ともかぶらなければ、選んだ数字がそのまま得点になります
        </p>
      </div>

      <div class="flex flex-wrap justify-center gap-2.5">
        <button
          :for={number <- 1..@game.max_number}
          id={"pick-#{number}"}
          type="button"
          phx-click={if(@can_act?, do: act(%{type: "pick", number: number}))}
          disabled={!@can_act?}
          aria-pressed={to_string(@game.picks[@player_id] == number)}
          class={[
            "size-14 rounded-xl border text-xl font-bold tabular-nums transition-colors",
            cond do
              @game.picks[@player_id] == number ->
                "border-indigo-600 bg-indigo-600 text-white"

              @can_act? ->
                "cursor-pointer border-slate-300 dark:border-slate-700 bg-white dark:bg-slate-800 text-slate-900 dark:text-white hover:border-indigo-500 hover:bg-indigo-50 dark:hover:bg-indigo-950"

              true ->
                "border-slate-200 dark:border-slate-800 bg-slate-100 dark:bg-slate-900 text-slate-400 dark:text-slate-600"
            end
          ]}
        >
          {number}
        </button>
      </div>

      <table id="number-pick-scores" class="w-full text-sm">
        <thead class="text-xs text-slate-500 dark:text-slate-400">
          <tr>
            <th scope="col" class="py-2 text-left font-medium">プレイヤー</th>
            <th scope="col" class="py-2 text-center font-medium">今回の数字</th>
            <th scope="col" class="py-2 text-right font-medium">合計</th>
          </tr>
        </thead>
        <tbody class="divide-y divide-slate-200 dark:divide-slate-800 border-t border-slate-200 dark:border-slate-800 text-slate-800 dark:text-slate-100">
          <tr
            :for={player <- @room.players}
            :if={score = @game.scores[player.id]}
            class={player.id not in @game.order && "opacity-60"}
          >
            <td class="py-2.5 max-w-40 truncate">{player.name}</td>
            <td class="py-2.5 text-center">{pick_label(@game, player.id)}</td>
            <td class="py-2.5 text-right font-bold tabular-nums">
              <span
                :if={gain = @game.gains[player.id]}
                class={[
                  "mr-2 text-xs",
                  if(gain > 0,
                    do: "text-emerald-700 dark:text-emerald-400",
                    else: "text-slate-500 dark:text-slate-400"
                  )
                ]}
              >
                +{gain}
              </span>
              {score}
            </td>
          </tr>
        </tbody>
      </table>
    </div>
    """
  end

  defp pick_label(game, player_id) do
    case game.picks[player_id] do
      :hidden -> "選択済み"
      nil -> if(game.phase == :picking and player_id in game.order, do: "考え中", else: "なし")
      number -> number
    end
  end
end
