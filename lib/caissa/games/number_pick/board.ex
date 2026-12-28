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
    <div id="number-pick-board" class="layout">
      <p class="intro">
        <strong id="number-pick-round">第{@game.round}回 / 全{@game.rounds}回</strong>
        誰ともかぶらなければ、選んだ数字がそのまま得点になります
      </p>

      <div class="numbers">
        <button
          :for={number <- 1..@game.max_number}
          id={"pick-#{number}"}
          type="button"
          phx-click={act(%{type: "pick", number: number})}
          disabled={!@can_act?}
          aria-pressed={to_string(@game.picks[@player_id] == number)}
        >
          {number}
        </button>
      </div>

      <table id="number-pick-scores" class="totals">
        <thead>
          <tr>
            <th scope="col">プレイヤー</th>
            <th scope="col">今回の数字</th>
            <th scope="col">合計</th>
          </tr>
        </thead>
        <tbody>
          <tr
            :for={player <- @room.players}
            :if={score = @game.scores[player.id]}
            class={player.id not in @game.order && "gone"}
          >
            <td>{player.name}</td>
            <td>{pick_label(@game, player.id)}</td>
            <td>
              <span
                :if={gain = @game.gains[player.id]}
                class={["gain", gain > 0 && "positive"]}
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
