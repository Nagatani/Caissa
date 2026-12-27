# 新しいボードゲームの追加ガイド

Caissa では、ルーム管理・プレイヤー管理・PubSub 同期などの共通処理が `Caissa.Room.*` に集約されています。新しいターン制ボードゲーム（オセロ、四目並べ、チェスなど）を追加する際は、以下の 4 ステップでプラグイン的に組み込むことができます。

## 全体フロー

1. **`Caissa.Game.Behaviour` を実装したゲームモジュールを作成**（`lib/caissa/games/<your_game>.ex`）
2. **ゲームレジストリに登録**（`lib/caissa/games.ex`）
3. **ゲームロジック単体のユニットテストを作成・実行**（`test/caissa/games/<your_game>_test.exs`）
4. **LiveView UI に盤面表示と操作イベントを追加**（`lib/caissa_web/live/room_live.ex` 等）

---

## Step 1: `Caissa.Game.Behaviour` を実装する

`lib/caissa/games/` ディレクトリ配下に新しいモジュールを作成し、`@behaviour Caissa.Game.Behaviour` を宣言します。

### 雛形から始める

```bash
mix caissa.gen.game treasure_hunt --players 2..4
```

制限時間・途中離脱・順位に対応した、すぐ動くゲームとテストを作ります。例のルールを自分のものに書き換えてください。

### 実装が必要なコールバック

| コールバック | 必須 | 説明 |
| --- | --- | --- |
| `init_state(options :: map()) :: game_state` | 必須 | 初期盤面・状態を生成する。`Room.Server` からは `%{players: players}` が渡される |
| `valid_players_count() :: Range.t() \| [pos_integer()]` | 必須 | 必要なプレイヤー人数（例: `2..2`、`2..4`、`[2, 4]`） |
| `handle_action(game_state, player_id, action)` | 必須 | アクションを検証し `{:ok, new_state}`、`{:ok, new_state, effects}`、`{:error, reason}` のいずれかを返す |
| `check_status(game_state)` | 必須 | `:ongoing`、`{:winner, player_id}`、`:draw`、`{:finished, %{rankings: [[player_id]]}}` のいずれかを返す |
| `metadata() :: %{id: String.t(), name: String.t(), description: String.t()}` | 任意 | ロビーのゲーム選択やルーム画面の表示名・説明文に使用 |
| `serialize_state(game_state) :: map()` | 任意 | 外部フロントエンド（REST API / Phoenix Channels）向けに内部状態を JSON 互換マップへ変換 |
| `parse_action(payload :: map()) :: {:ok, action} \| {:error, reason}` | 任意 | 外部フロントエンドから送られた JSON マップを内部アクションへ変換 |
| `handle_player_left(game_state, player_id) :: {:ok, game_state}` | 任意 | 対局中に離脱した人を除いて続行する。未実装なら、残り 1 人の勝ちまたは中断になる。**3 人以上のゲームでは実装を推奨** |
| `handle_timeout(game_state, timer_name)` | 任意 | 自分で開始したタイマーが切れたときの処理。タイマーを使うゲームでは必須 |
| `active_players(game_state) :: [player_id]` | 任意 | 今操作できる人（表示用）。未実装なら `current_turn` を使う |
| `bot_actions(game_state, player_id) :: [action]` | 任意 | ボットが選べる手の一覧（1 つ以上）。実装すると、ホストがボットを追加できる。ボットはこの中からランダムに選ぶため、良い手だけを返せば強くなる。渡される状態は `view_state/2` を通したもの |
| `disconnect_policy() :: :forfeit \| :bot` | 任意 | 対局中に切断した人が時間内に戻らないときの扱い。`:forfeit`（デフォルト）は棄権、`:bot` は本人が戻るまでボットが代打する。`:bot` には `bot_actions/2` も必要。自分で退出した場合は常に棄権 |
| `view_state(game_state, viewer) :: game_state` | 任意 | 他人の手札など、`viewer`（プレイヤー ID または `:spectator`）に見せない情報を隠す |

### 実装例（スケルトン: `Caissa.Games.Reversi`）

```elixir
defmodule Caissa.Games.Reversi do
  @behaviour Caissa.Game.Behaviour

  @impl true
  def metadata do
    %{
      id: "reversi",
      name: "Reversi (オセロ)",
      description: "8×8の盤面で相手の石を挟んで裏返す対戦ゲーム"
    }
  end

  @impl true
  def valid_players_count, do: 2..2

  @impl true
  def init_state(options \\ %{}) do
    # Room.Server からは %{players: [%{id: ..., name: ...}, ...]} が渡される。
    # ユニットテストのしやすさのため、文字列 ID のリストも受け取れるようにすると便利です。
    player_ids =
      options
      |> Map.get(:players, [])
      |> Enum.map(fn
        %{id: id} -> id
        id when is_binary(id) -> id
      end)

    p1 = Enum.at(player_ids, 0)
    p2 = Enum.at(player_ids, 1)

    %{
      board: initial_board(),
      players: %{black: p1, white: p2},
      # marks_by_player を持たせると Room.Server が各プレイヤーの role を自動設定します
      marks_by_player: %{p1 => :black, p2 => :white},
      current_turn: p1,
      winner: nil
    }
  end

  @impl true
  def handle_action(state, player_id, {:place, row, col}) do
    with :ok <- ensure_ongoing(state),
         :ok <- ensure_players_turn(state, player_id),
         {:ok, new_board} <- apply_move(state.board, state.marks_by_player[player_id], row, col) do
      {:ok, advance_turn(%{state | board: new_board})}
    end
  end

  def handle_action(_state, _player_id, _action), do: {:error, :invalid_action}

  @impl true
  def check_status(%{winner: winner}) when is_binary(winner), do: {:winner, winner}
  def check_status(state), do: if(board_full_or_no_moves?(state), do: :draw, else: :ongoing)
end
```

### 順位・制限時間・同時手番・非公開情報

**順位**は、1 位から順にグループで返します。同じグループは同順位です。チーム戦では、チームを 1 つのグループにします。

```elixir
def check_status(%{over?: true}), do: {:finished, %{rankings: [["p2"], ["p1", "p3"]]}}
```

**制限時間**は、新しい状態と一緒に「してほしいこと（effect）」を返して設定します。ゲーム側でプロセスやタイマーを扱う必要はありません。

```elixir
# 次の人に 30 秒の制限時間を付ける。同じ名前のタイマーは上書きされる
def handle_action(state, player_id, action) do
  {:ok, next_state, [{:timer, :turn, 30_000}]}
end

def handle_timeout(state, :turn), do: {:ok, skip_turn(state), [{:timer, :turn, 30_000}]}
```

- 対局の最初から付ける場合は、`init_state/1` で `{:ok, state, [{:timer, :turn, 30_000}]}` を返します。
- 取り消しは `{:cancel_timer, :turn}` です。対局が終わると、タイマーはすべて自動で取り消されます。

**同時手番**では、手番を確認せずに全員の操作を受け付け、揃うか時間切れになったら結果を計算します。操作は届いた順に 1 件ずつ処理されるため、競合への対策は不要です。`active_players/1` では、まだ操作していない人を返します。

**非公開情報**は `view_state/2` で隠します。返す状態は、元の状態と同じ形にしてください。この結果だけが LiveView・Channels・REST に渡ります。

組み合わせた実例は [`Caissa.Games.NumberPick`](../lib/caissa/games/number_pick.ex) です。

3人以上・制限時間・離脱・順位の実例は [`Caissa.Games.ColorReversi`](../lib/caissa/games/color_reversi.ex) を参照してください。

### 実装時のポイント

- **補助関数**: [`Caissa.Game.Helpers`](../lib/caissa/game/helpers.ex) に、参加者 ID の取り出し（`player_ids/1`）、手番の巡回（`next_player/2`）、得点からの順位付け（`rank_by_score/3`）があります。- **純粋関数として保つ**: ゲームモジュール内ではプロセスや PubSub を意識せず、入力の `game_state` から新しい `game_state` を返す純粋な状態遷移として実装してください。
- **`marks_by_player` マップ**: `init_state/1` が返すマップに `marks_by_player: %{player_id => role_atom}` を含めると、`Caissa.Room.Server` が自動でプレイヤー構造体の `role` フィールドを更新します。
- **人数に幅がある場合**: `2..4` のように指定すると、満員で自動開始、最小人数以上ならホストが開始できます。`init_state/1` には実際に参加した人だけが渡されます。
- **例外を出しても対局は壊れません**: ルームが捕捉して `{:error, :game_error}` を返し、ログに記録します。不正な操作には、例外ではなく `{:error, reason}` を返してください。
- **アクション形式は自由**: `{:place, pos}`、`{:move, from, to}`、`:pass` など、そのゲームに自然なタプルやマップを定義できます。
- **エラー理由の設計**: `:not_your_turn`, `:invalid_move`, `:game_already_finished` などの分かりやすいアトム（または日本語メッセージ文字列）を返すと、LiveView 側のフラッシュ表示にそのまま活かせます。

リファレンス実装として `lib/caissa/games/tic_tac_toe.ex` もあわせて参照してください。

---

## Step 2: `Caissa.Games` に登録する

`lib/caissa/games.ex` の `@games` リストに新しいモジュールを追加します。

```elixir
@games [
  Caissa.Games.TicTacToe,
  Caissa.Games.Reversi
]
```

これだけで以下が自動的に有効になります：
- ロビー画面（`CaissaWeb.LobbyLive`）の「ゲーム種別」セレクトボックスに新しいゲームが表示される
- `Caissa.Games.fetch_module("reversi")` で安全にモジュール解決できる（ユーザー入力を `String.to_atom/1` せずに安全に変換）
- `Caissa.Room.Manager.create_room(game_id: "reversi")` でルームを生成できる

---

## Step 3: ゲームロジック単体のユニットテストを書く

`test/caissa/games/<your_game>_test.exs` を作成し、プロセスを起動せずに純粋なロジックを網羅的にテストします。

テストすべき観点の例：
- `valid_players_count/0` と `Caissa.Games.fetch_module/1` の確認
- `init_state/1` の初期盤面・先攻/後攻の割り当て確認
- 手番外・非参加者・不正座標・ルール違反のエラー検証
- 勝利条件（全パターン）と引き分け条件の検証
- 終了後のアクション拒否（`:game_already_finished`）

```bash
mix test test/caissa/games/<your_game>_test.exs
```

また、ルーム基盤（`Caissa.Room.Manager`）経由での動作は `game_module: Caissa.Games.YourGame` を指定するだけで既存の OTP 基盤がそのまま動作します。

---

## Step 4: LiveView UI に盤面表示を追加する（任意・外部 API 専用なら省略可）

盤面 UI は [`CaissaWeb.GameBoards`](../lib/caissa_web/components/game_boards.ex) にゲームごとの関数コンポーネントとして集約されています。

1. `lib/caissa_web/components/game_boards.ex` の `board/1` に新しいゲームの分岐と盤面コンポーネント（例: `connect_four_board/1`）を追加します。
   - ※ `board/1` にはフォールバック節があるため、外部フロントエンド専用のゲームとして追加する場合は省略してもクラッシュしません。
   - グリッドのセルが文字サイズで縦に伸びないよう、グリッドに `grid-rows-*`、各セルに `aspect-square w-full h-full min-h-0 overflow-hidden` を指定してください。
   - 操作は `act/1` で送ります。内容は外部クライアントが送る JSON と同じで、`parse_action/1` を通って `handle_action/3` に渡ります。`RoomLive` にイベントを追加する必要はありません。

     ```heex
     <button phx-click={if(can_click, do: act(%{type: "place", position: pos}))}>
     ```
   - 操作できるかどうかは `my_turn?/2` で判定します。同時手番のゲームでもそのまま使えます。
2. [`CaissaWeb.GamePresentation`](../lib/caissa_web/game_presentation.ex) の `seats/1` に、席ごとの記号・色・名前を参加順に追加します。色だけに頼らず、記号でも区別できるようにしてください。ゲーム独自のエラー理由があれば、`error_message/1` に文言を追加します。

手番の案内、残り時間、順位表、開始・退出・再戦のボタンは `RoomLive` が共通で表示します。

---

## よくあるつまずきポイント（CI・実装時の注意点）

### 1. Elixir 1.18 のガード節レンジ警告で CI が落ちる
CI（`.github/workflows/ci.yml`）では `mix compile --warnings-as-errors` を実行しているため、**コンパイル警告が 1 件でもあるとビルド失敗**になります。

Elixir 1.18 では、ガード節の中でモジュール属性を含む式レンジ（例: `0..(@cols - 1)`）を書くとステップ省略の警告が出ます。

```elixir
# NG: Elixir 1.18 で警告（--warnings-as-errors で失敗）
defp parse_column(col) when is_integer(col) and col in 0..(@cols - 1), do: {:ok, col}

# OK（推奨）: 不等号比較で書く
defp parse_column(col) when is_integer(col) and col >= 0 and col < @cols, do: {:ok, col}

# OK: ステップを明示する
defp parse_column(col) when is_integer(col) and col in 0..(@cols - 1)//1, do: {:ok, col}
```

### 2. プッシュ前に `mix precommit` を実行する
CI では `mix format --check-formatted`・`mix compile --warnings-as-errors`・`mix test`・`mix hex.audit` を検証します。PR をプッシュする前にローカルで以下を実行しておくと、フォーマット漏れや警告エラーを事前に防げます：

```bash
mix precommit
```

### 3. `lib/caissa/games.ex` に登録すると LiveView ロビーにも表示される
`@games` に追加したゲームは REST API (`GET /api/games`) だけでなく、LiveView のロビー画面（`/`）のゲーム選択にも自動で表示されます。LiveView 上でも遊べるようにしたい場合は Step 4（`GameBoards` / `GamePresentation`）もセットで実装してください。

---

## 追加完了前のチェックリスト

- [ ] `Caissa.Game.Behaviour` の 4 つの必須コールバック（+ `metadata/0`, 外部 API 用に `serialize_state/1`, `parse_action/1`）を実装した
- [ ] `lib/caissa/games.ex` の `@games` に追加した
- [ ] `test/caissa/games/` にユニットテストを追加した
- [ ] `test/caissa/games/conformance_test.exs` に追加した（ランダムな対局で、例外・JSON 変換・進行の停止・順位の漏れを確認する。追加しないとテストが失敗する）
- [ ] （LiveView 対応する場合）`CaissaWeb.GameBoards` と `CaissaWeb.GamePresentation` に対応し、LiveView テストを追加した
- [ ] `mix precommit` を実行し、コンパイル警告ゼロ・フォーマット済み・全テスト通過を確認した
