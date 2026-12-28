# はじめてのゲーム作り（30分）

Caissa に、自分で考えたゲームを追加する手順です。題材は **宝探し**（2〜4人）です。

> 5×5 のマスのどこかに宝が5つ隠れています。順番に1マスずつ掘り、宝を見つけたら1点で、続けてもう一度掘れます。外れたマスには、周囲8マスにある宝の数が出ます。すべての宝が見つかったら、得点で順位が決まります。

あなたが書くのは **ルール** と **盤面**、盤面の **CSS** の3つのファイルだけです。部屋の作成、招待、通信、制限時間の表示、切断と再接続、観戦、ボット、順位表は Caissa が受け持ちます。

Elixir が初めての場合は、先に [公式の入門（英語）](https://hexdocs.pm/elixir/introduction.html) の「Pattern matching」と「Maps」まで目を通しておくと読みやすくなります。

## 1. 準備する

[Elixir](https://elixir-lang.org/install.html) 1.17 以上をインストールし、Phoenix のアプリを作ります。Caissa は、そのアプリに組み込むライブラリです。

```bash
mix archive.install hex phx_new
mix phx.new arcade --no-ecto --no-mailer --no-tailwind
cd arcade
```

`mix.exs` の `deps` の一覧に `{:caissa, github: "Nagatani/Caissa", tag: "v0.4.0"},` の1行を足します。取り込んで、アプリに組み込みます。

```bash
mix deps.get
mix caissa.install
```

## 2. 雛形を作って、遊んでみる

```bash
mix caissa.gen.game treasure_hunt --players 2..4
mix assets.build
mix phx.server
```

<http://localhost:4000/games> を開き、ゲーム種別から **Treasure Hunt** を選んで部屋を作ります。「ボットを追加」を押せば1人でも試せます。この時点では、1〜3点を順番に足していくだけのゲームです。

作られたファイルは次のとおりです。

| ファイル | 役割 |
| --- | --- |
| `lib/my_games/treasure_hunt/game.ex` | ルール |
| `lib/my_games/treasure_hunt/board.ex` | 盤面 |
| `lib/my_games/treasure_hunt/board.css` | 盤面の見た目 |
| `test/my_games/treasure_hunt_test.exs` | 自動テスト |
| `config/config.exs` | ゲームの一覧（1行追加される） |

サーバーを動かしたままファイルを保存すると、画面に反映されます。`config/config.exs` を変えたときだけ、サーバーの再起動が必要です。

## 3. ルールを書く

ゲームは「**今の状態**」と「**誰が何をしたか**」から「**次の状態**」を作る関数の集まりです。通信や時計のことは考えません。

`game.ex` を次の内容に置き換えます。

```elixir
# lib/my_games/treasure_hunt/game.ex
defmodule MyGames.TreasureHunt do
  @moduledoc "隠された宝を順番に掘り当てるゲーム。"

  @behaviour Caissa.Game.Behaviour

  alias Caissa.Game.Helpers

  @size 5
  @cells @size * @size
  @treasures 5
  @turn_ms :timer.seconds(30)

  # ロビーに出る名前と説明
  @impl true
  def metadata do
    %{
      id: "treasure_hunt",
      name: "Treasure Hunt (宝探し)",
      description: "5×5のマスを順番に掘り、隠れた宝を多く見つけた人が勝ち。外れたマスには周囲の宝の数が出ます"
    }
  end

  @impl true
  def valid_players_count, do: 2..4

  # 対局の開始: 最初の状態と、最初の制限時間を返す
  @impl true
  def init_state(options) do
    order = Helpers.player_ids(options)

    state = %{
      order: order,
      current_turn: hd(order),
      treasures: Enum.take_random(0..(@cells - 1), @treasures),
      remaining: @treasures,
      dug: %{},
      scores: Map.new(order, &{&1, 0}),
      left: []
    }

    {:ok, state, turn_timer()}
  end

  # 操作: 正しければ次の状態を、間違っていれば理由を返す
  @impl true
  def handle_action(%{current_turn: turn}, player_id, _action) when turn != player_id do
    {:error, :not_your_turn}
  end

  def handle_action(state, player_id, {:dig, cell}) when cell >= 0 and cell < @cells do
    cond do
      Map.has_key?(state.dug, cell) ->
        {:error, :already_dug}

      # 当たり: 1点もらい、手番はそのまま
      cell in state.treasures ->
        state = put_in(state.dug[cell], "treasure")
        state = update_in(state.scores[player_id], &(&1 + 1))
        {:ok, %{state | remaining: state.remaining - 1}, turn_timer()}

      # 外れ: ヒントを残して次の人へ
      true ->
        state = put_in(state.dug[cell], hint(state, cell))
        {:ok, next_turn(state), turn_timer()}
    end
  end

  def handle_action(_state, _player_id, _action), do: {:error, :invalid_action}

  # 時間切れ: 何もせず次の人へ
  @impl true
  def handle_timeout(state, :turn), do: {:ok, next_turn(state), turn_timer()}

  # 途中で抜けた人を、手番の順から外す
  @impl true
  def handle_player_left(state, player_id) do
    state = if state.current_turn == player_id, do: next_turn(state), else: state

    {:ok, %{state | order: List.delete(state.order, player_id), left: [player_id | state.left]},
     turn_timer()}
  end

  # 終わったかどうか: 宝がなくなるか、1人だけになったら順位を付ける
  @impl true
  def check_status(state) do
    if state.remaining == 0 or length(state.order) < 2 do
      Helpers.rank_by_score(state.order, state.scores, state.left)
    else
      :ongoing
    end
  end

  # 画面や通信に出す前に、宝の場所を隠す
  @impl true
  def view_state(state, _viewer), do: %{state | treasures: []}

  # ボットが選べる手。切断した人の代わりも、ボットが務める
  @impl true
  def bot_actions(state, _player_id) do
    for cell <- 0..(@cells - 1), not Map.has_key?(state.dug, cell), do: {:dig, cell}
  end

  @impl true
  def disconnect_policy, do: :bot

  # 盤面や外部クライアントが送る JSON を、操作に変換する
  @impl true
  def parse_action(%{"type" => "dig", "cell" => cell}) when is_integer(cell),
    do: {:ok, {:dig, cell}}

  def parse_action(_payload), do: {:error, :invalid_action}

  # 外部クライアントへ送る内容。JSON にできる値だけを含める
  @impl true
  def serialize_state(state), do: Map.drop(state, [:treasures, :left])

  defp next_turn(state) do
    %{state | current_turn: Helpers.next_player(state.order, state.current_turn)}
  end

  defp turn_timer, do: [{:timer, :turn, @turn_ms}]

  # 周囲8マスにある宝の数
  defp hint(state, cell) do
    Enum.count(state.treasures, fn treasure ->
      abs(div(treasure, @size) - div(cell, @size)) <= 1 and
        abs(rem(treasure, @size) - rem(cell, @size)) <= 1
    end)
  end
end
```

押さえておきたいのは、次の3点です。

- **操作は必ず `handle_action/3` で確かめる。** 画面のボタンを無効にしていても、不正な操作は届くことがあります。例外は出さず、`{:error, 理由}` を返します。
- **制限時間は、状態と一緒に返す。** `{:timer, :turn, ミリ秒}` を返すと、時間切れのときに `handle_timeout/2` が呼ばれます。残り時間は画面に自動で出ます。
- **秘密は `view_state/2` で隠す。** ここで消し忘れた情報は、ブラウザの開発者ツールなどで見られてしまいます。ボットにも、隠したあとの状態だけが渡ります。

## 4. 盤面を書く

`board.ex` を次の内容に置き換えます。

```elixir
# lib/my_games/treasure_hunt/board.ex
defmodule MyGames.TreasureHunt.Board do
  @moduledoc false

  use CaissaWeb.GameBoard

  # 参加した順の、記号・色・名前
  @impl true
  def seats do
    [
      {"●", "caissa-red", "赤"},
      {"▲", "caissa-blue", "青"},
      {"■", "caissa-green", "緑"},
      {"◆", "caissa-yellow", "黄"}
    ]
  end

  # ゲーム独自のエラー理由の文言
  @impl true
  def error_messages, do: %{already_dug: "そのマスはもう掘られています。"}

  @impl true
  def board(assigns) do
    ~H"""
    <div class="layout">
      <p id="treasure-hunt-remaining" class="remaining">残りの宝: {@game.remaining}</p>

      <div id="treasure-hunt-board" class="board">
        <button
          :for={cell <- 0..24}
          id={"cell-#{cell}"}
          type="button"
          phx-click={act(%{type: "dig", cell: cell})}
          disabled={!@can_act? or Map.has_key?(@game.dug, cell)}
          aria-label={"#{div(cell, 5) + 1}行#{rem(cell, 5) + 1}列"}
          class={["cell", look(@game.dug[cell])]}
        >
          {if(@game.dug[cell] == "treasure", do: "★", else: @game.dug[cell])}
        </button>
      </div>

      <ul id="treasure-hunt-scores" class="scores">
        <li :for={{player_id, score} <- @game.scores}>
          {player_name(@room, player_id)} <strong>{score}</strong>
        </li>
      </ul>
    </div>
    """
  end

  # 掘ったマスの見た目を、クラス名で分ける
  defp look(nil), do: nil
  defp look("treasure"), do: "treasure"
  defp look(_number), do: "hint"
end
```

盤面では次のものを使えます。

| 名前 | 内容 |
| --- | --- |
| `@game` | 今の状態（`view_state/2` を通したもの） |
| `@can_act?` | 見ている人が今操作できるか。観戦者は常に `false` |
| `@player_id` / `@room` | 見ている人の ID と、部屋の情報（`@room.players` など） |
| `act(%{...})` | `phx-click` に指定すると、`parse_action/1` に JSON として届く |
| `set_ui(%{...})` / `@ui` | 「選択中の駒」など、見ている人だけの状態を覚える。`set_ui(%{selected: 3})` は `@ui["selected"]` で読む |
| `player_name(@room, id)` | プレイヤーの名前 |

盤面は対局が始まってから表示されるので、`@game` が空の場合を考える必要はありません。

`board.css` は次の内容に置き換えます。`board.ex` と同じフォルダに置くだけで読み込まれ、**この盤面の中にだけ**効くので、`.cell` のような短い名前を使えます。

```css
/* lib/my_games/treasure_hunt/board.css */
.layout {
  display: grid;
  gap: 1.25rem;
  inline-size: min(100%, 24rem);
}

.remaining {
  color: var(--caissa-muted);
  text-align: center;
}

.board {
  display: grid;
  grid-template: repeat(5, 1fr) / repeat(5, 1fr);
  gap: 0.5rem;
  aspect-ratio: 1;
}

.cell {
  min-block-size: 0;
  border-radius: 0.5rem;
  background: #92400e;
  font-size: 1.25rem;
  font-weight: 700;

  &:enabled:hover {
    background: #b45309;
  }

  &.hint {
    background: var(--caissa-sunken);
  }

  &.treasure {
    background: #fcd34d;
    color: #451a03;
  }
}

.scores li {
  display: flex;
  justify-content: space-between;
  padding-block: 0.5rem;
  border-block-end: 1px solid var(--caissa-border);
}
```

`--caissa-` で始まる変数は、明るい配色と暗い配色の両方に合う色です。[一覧](installation.md#見た目を変える) から選べます。自分で両方の色を決めるときは、`light-dark(#fff, #111)` のように書きます。

保存してサーバーを再起動し、新しい部屋を作って遊んでみてください。ルールを変えたあとは、前の部屋ではなく**新しい部屋**で試します。

## 5. 自動テストで確かめる

```bash
mix test test/my_games
```

雛形のテストの1つ目は、ボットの手・時間切れ・途中退出を混ぜたランダムな対局を最後まで行い、止まったり、例外が出たり、JSON にできなかったりしないかを調べます。ルールを変えてもそのまま使えます。

2つ目は雛形の操作（`add`）を確かめるものなので、宝探しに合わせて書き換えます。自分のルールの確認も、ここに足していきます。

```elixir
# test/my_games/treasure_hunt_test.exs
defmodule MyGames.TreasureHuntTest do
  use ExUnit.Case, async: true

  alias MyGames.TreasureHunt, as: Game

  test "random matches are well behaved" do
    Caissa.GameConformance.check(Game)
  end

  test "宝を見つけると1点もらえて、続けて掘れる" do
    {:ok, state, _timers} = Game.init_state(%{players: ["a", "b"]})
    state = %{state | treasures: [0, 1, 2, 3, 4]}

    {:ok, state, _timers} = Game.handle_action(state, "a", {:dig, 0})
    assert state.scores["a"] == 1
    assert state.current_turn == "a"

    {:ok, state, _timers} = Game.handle_action(state, "a", {:dig, 6})
    assert state.dug[6] == 3
    assert state.current_turn == "b"
  end

  test "宝の場所は誰にも見えない" do
    {:ok, state, _timers} = Game.init_state(%{players: ["a", "b"]})
    assert Game.view_state(state, "a").treasures == []
  end
end
```

最後に `mix precommit` を実行します。書式の整形、警告の確認、全テストをまとめて行います。

## 6. 友達と遊ぶ

[公開の手順](deploy_flyio.md) に沿って公開し、部屋の「招待URLをコピー」で友達を呼びます。

## 作りたいゲームに合わせて

| やりたいこと | 方法 | 手本 |
| --- | --- | --- |
| 全員が同時に操作する | 手番を確かめず、揃うか時間切れで結果を出す。`active_players/1` でまだの人を返す | [数字選び](../lib/caissa/games/number_pick/game.ex) |
| 自分の手札だけ見せる | `view_state(state, viewer)` で、`viewer` 以外の手札を隠す | [数字選び](../lib/caissa/games/number_pick/game.ex) |
| 駒を選んでから動かす | 盤面で `set_ui/1` を使う | [チェス](../lib/caissa/games/chess/board.ex) |
| チームで戦う | 順位で、同じチームの人を1つのグループにする: `[["a", "c"], ["b", "d"]]` | [ガイド](adding_a_game.md) |
| ボットを強くする | `bot_actions/2` で、良い手だけを返す | [ガイド](adding_a_game.md) |
| 切断したら棄権にする | `disconnect_policy/0` で `:forfeit` を返す | [ガイド](adding_a_game.md) |
| 同梱のゲームを外す | `config/config.exs` の一覧から行を消す | |
| 見出しや URL を変える、ログインを必須にする | `caissa_live` のオプションを使う | [組み込みの詳細](installation.md) |

すべての機能は [ゲーム作りのガイド](adding_a_game.md) にまとめています。

## うまくいかないとき

| 症状 | 確認すること |
| --- | --- |
| ロビーに出てこない | `config/config.exs` に追加したか。サーバーを再起動したか |
| サーバーが起動しない | エラーに出ているモジュール名と関数名。`config/config.exs` の名前の間違いや、必須の関数の不足が分かる |
| 「ゲームの処理中に問題が起きました」と出る | サーバーのログ。例外の場所が出ている。対局は直前の状態のまま続けられる |
| ボタンを押しても「操作を完了できませんでした」と出る | `act/1` の内容と `parse_action/1` の形が合っているか。`error_messages/0` に理由を足すと、文言を変えられる |
| 「ボットを追加」が出ない | `bot_actions/2` を書いたか |
| 盤面が表示されない | モジュール名が `ゲーム名.Board` になっているか |
| 盤面の色や配置が付かない | `board.css` が `board.ex` と同じフォルダにあるか。クラス名と、`{` `}` の数が合っているか |

## Caissa を更新する

[リリースの一覧](https://github.com/Nagatani/Caissa/releases) で新しい版と変更点を確認し、`mix.exs` の `tag:` をその版に書き換えます。

```bash
mix deps.get
mix precommit
```
