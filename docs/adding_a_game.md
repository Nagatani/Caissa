# ゲーム作りのガイド

ゲームを作るときに使える機能の一覧です。初めての場合は、先に [はじめてのゲーム作り（30分）](tutorial.md) を読んでください。

## 全体像

1つのゲームは、1つのフォルダにまとまっています。

| ファイル | 役割 |
| --- | --- |
| `lib/my_games/<名前>/game.ex` | ルール（`Caissa.Game.Behaviour`） |
| `lib/my_games/<名前>/board.ex` | ブラウザの盤面（`CaissaWeb.GameBoard`）。外部クライアント専用なら不要 |
| `test/my_games/<名前>_test.exs` | 自動テスト |
| `config/config.exs` | ゲームの一覧（`config :caissa, :games`）。ここにモジュール名を1行書く |

次のコマンドが、すべてを作成・登録します。作った直後から遊べます。

```bash
mix caissa.gen.game treasure_hunt --players 2..4
```

同梱のゲームは [`lib/caissa/games/`](../lib/caissa/games) に同じ構成で入っています。

---

## ルール（`game.ex`）

### コールバック

| コールバック | 必須 | 説明 |
| --- | --- | --- |
| `init_state(options :: map()) :: game_state` | 必須 | 初期盤面・状態を生成する。`Room.Server` からは `%{players: players}` が渡される |
| `valid_players_count() :: Range.t() \| [pos_integer()]` | 必須 | 必要なプレイヤー人数（例: `2..2`、`2..4`、`[2, 4]`） |
| `handle_action(game_state, player_id, action)` | 必須 | アクションを検証し `{:ok, new_state}`、`{:ok, new_state, effects}`、`{:error, reason}` のいずれかを返す |
| `check_status(game_state)` | 必須 | `:ongoing`、`{:winner, player_id}`、`:draw`、`{:finished, %{rankings: [[player_id]]}}` のいずれかを返す |
| `metadata() :: %{id: String.t(), name: String.t(), description: String.t()}` | 任意 | ロビーのゲーム選択やルーム画面の表示名・説明文に使用 |
| `serialize_state(game_state) :: map()` | 任意 | 外部フロントエンド（REST API / Phoenix Channels）向けに内部状態を JSON 互換マップへ変換 |
| `parse_action(payload :: map()) :: {:ok, action} \| {:error, reason}` | 任意 | 盤面や外部フロントエンドから送られた JSON マップを内部アクションへ変換。書かない場合はマップのまま `handle_action/3` に渡る |
| `handle_player_left(game_state, player_id) :: {:ok, game_state}` | 任意 | 対局中に離脱した人を除いて続行する。未実装なら、残り 1 人の勝ちまたは中断になる。**3 人以上のゲームでは実装を推奨** |
| `handle_timeout(game_state, timer_name)` | 任意 | 自分で開始したタイマーが切れたときの処理。タイマーを使うゲームでは必須 |
| `active_players(game_state) :: [player_id]` | 任意 | 今操作できる人（表示用）。未実装なら `current_turn` を使う |
| `bot_actions(game_state, player_id) :: [action]` | 任意 | ボットが選べる手の一覧（1 つ以上）。実装すると、ホストがボットを追加できる。ボットはこの中からランダムに選ぶため、良い手だけを返せば強くなる。渡される状態は `view_state/2` を通したもの |
| `disconnect_policy() :: :forfeit \| :bot` | 任意 | 対局中に切断した人が時間内に戻らないときの扱い。`:forfeit`（デフォルト）は棄権、`:bot` は本人が戻るまでボットが代打する。`:bot` には `bot_actions/2` も必要。自分で退出した場合は常に棄権 |
| `view_state(game_state, viewer) :: game_state` | 任意 | 他人の手札など、`viewer`（プレイヤー ID または `:spectator`）に見せない情報を隠す |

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

組み合わせた実例は [`Caissa.Games.NumberPick`](../lib/caissa/games/number_pick/game.ex) です。

3人以上・制限時間・離脱・順位の実例は [`Caissa.Games.ColorReversi`](../lib/caissa/games/color_reversi/game.ex) を参照してください。

### 実装時のポイント

- **補助関数**: [`Caissa.Game.Helpers`](../lib/caissa/game/helpers.ex) に、参加者 ID の取り出し（`player_ids/1`）、手番の巡回（`next_player/2`）、得点からの順位付け（`rank_by_score/3`）があります。
- **純粋関数として保つ**: ゲームモジュール内ではプロセスや PubSub を意識せず、入力の `game_state` から新しい `game_state` を返す純粋な状態遷移として実装してください。
- **`marks_by_player` マップ**: `init_state/1` が返すマップに `marks_by_player: %{player_id => role_atom}` を含めると、`Caissa.Room.Server` が自動でプレイヤー構造体の `role` フィールドを更新します。
- **人数に幅がある場合**: `2..4` のように指定すると、満員で自動開始、最小人数以上ならホストが開始できます。`init_state/1` には実際に参加した人だけが渡されます。
- **例外を出しても対局は壊れません**: ルームが捕捉して `{:error, :game_error}` を返し、ログに記録します。不正な操作には、例外ではなく `{:error, reason}` を返してください。
- **アクション形式は自由**: `{:place, pos}`、`{:move, from, to}`、`:pass` など、そのゲームに自然なタプルやマップを定義できます。
- **エラー理由の設計**: `:already_dug` のような分かりやすいアトムを返し、画面に出す文言は盤面の `error_messages/0` に書きます。文字列を返すと、そのまま表示されます。

最も短い実装は [`Caissa.Games.TicTacToe`](../lib/caissa/games/tic_tac_toe/game.ex) です。

---

## 盤面（`board.ex`）

`MyGames.TreasureHunt` の盤面は `MyGames.TreasureHunt.Board` です。名前で見つけるため、登録は要りません。

| コールバック | 必須 | 説明 |
| --- | --- | --- |
| `board(assigns)` | 必須 | 盤面を描く。対局が始まってから呼ばれる |
| `seats() :: [{記号, CSSクラス, 名前}]` | 任意 | 参加した順の席の見た目。クラスは `caissa-red`、`-blue`、`-green`、`-yellow`、`-black`、`-white` か、`board.css` に書いたもの。色だけに頼らず、記号でも区別できるようにする |
| `error_messages() :: %{atom => 文言}` | 任意 | ゲーム独自のエラー理由の文言 |

`board/1` では `@game`、`@can_act?`、`@player_id`、`@room`、`@ui` が使えます。内容は [`CaissaWeb.GameBoard`](../lib/caissa_web/game_board.ex) を参照してください。

```heex
<button phx-click={act(%{type: "place", position: pos})} disabled={!@can_act?}>
```

- **操作**は `act/1` で送ります。外部クライアントが送る JSON と同じ内容で、`parse_action/1` を通って `handle_action/3` に渡ります。
- **選択中の駒など、見ている人だけの状態**は `set_ui/1` で覚え、`@ui["キー"]` で読みます。操作が成功したときと、操作できない間は空に戻ります。ブラウザから届く値なので、存在しない駒などが入っていても例外が出ないように書いてください。

### 見た目（`board.css`）

`board.ex` と同じ名前の `.css` ファイルを隣に置くと、自動で読み込まれます。登録もビルドの設定も要りません。

- **その盤面の中にだけ効きます。** 盤面の要素の中に入れ子にして配信するため、`.cell` のような短い名前を使えます。`&` は盤面全体を指します。`@keyframes` も書けますが、名前は全体で共有されるので `treasure-hunt-shine` のようにゲーム名を付けます。
- **色は変数から選びます。** `var(--caissa-border)` などは明暗の両方に合います。[一覧はこちら](installation.md#見た目を変える)。独自の色は `light-dark(明るいとき, 暗いとき)` で書きます。
- **用意されている部品**: `caissa-button`（強調は `caissa-primary` を追加）、`caissa-badge`、読み上げ専用の `caissa-sr-only`、`<.icon name="trophy" />`。
- **マスが文字の大きさで縦に伸びないように**、グリッドには `grid-template` で行数も指定し、各マスに `min-block-size: 0` を付けます。
- **駒の大きさを盤面に合わせる**には、盤面に `container-type: inline-size` を付け、駒の `font-size` を `cqi` で指定します。手本は [チェスの `board.css`](../lib/caissa/games/chess/board.css) です。

手番の案内、残り時間、順位表、参加者欄、開始・退出・再戦のボタンは共通で表示されます。

---

## テスト

`Caissa.GameConformance.check(MyGames.TreasureHunt)` は、時間切れや途中退出を混ぜたランダムな対局を行い、例外・JSON 変換の失敗・進行の停止・順位の漏れを見つけます。手は `bot_actions/2` から選びます。ボットに対応しないゲームでは、JSON の操作を返す関数を2つ目の引数に渡します。

ルール自体は、プロセスを起動せずに関数を直接呼んで確かめます。勝利条件、手番外や範囲外の操作、終了条件を書いておくと安心です。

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

### 3. 一覧の間違いは起動時に分かる
`config/config.exs` のモジュール名の間違い、必須の関数の不足、ID の重複があると、サーバーは起動せず、原因を表示します。変更を反映するには再起動が必要です。

---

## 完成前のチェックリスト

- [ ] 必須の4つのコールバックと、`metadata/0`・`parse_action/1`・`serialize_state/1` を書いた
- [ ] 秘密の情報を `view_state/2` で隠した
- [ ] `config/config.exs` に追加した
- [ ] `Caissa.GameConformance.check/1` と、自分のルールのテストを書いた
- [ ] スマートフォンの幅と、ダークモードで盤面を確認した
- [ ] `mix precommit` が成功した
