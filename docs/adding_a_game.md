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

### 実装が必要なコールバック

| コールバック | 必須 | 説明 |
| --- | --- | --- |
| `init_state(options :: map()) :: game_state` | 必須 | 初期盤面・状態を生成する。`Room.Server` からは `%{players: players}` が渡される |
| `valid_players_count() :: Range.t() \| [pos_integer()]` | 必須 | 必要なプレイヤー人数（例: `2..2`、`2..4`、`[2, 4]`） |
| `handle_action(game_state, player_id, action)` | 必須 | アクションを検証し `{:ok, new_state}` または `{:error, reason}` を返す |
| `check_status(game_state)` | 必須 | `:ongoing`、`{:winner, player_id}`、`:draw` のいずれかを返す |
| `metadata() :: %{id: String.t(), name: String.t(), description: String.t()}` | 任意 | ロビーのゲーム選択やルーム画面の表示名・説明文に使用 |
| `serialize_state(game_state) :: map()` | 任意 | 外部フロントエンド（REST API / Phoenix Channels）向けに内部状態を JSON 互換マップへ変換 |
| `parse_action(payload :: map()) :: {:ok, action} \| {:error, reason}` | 任意 | 外部フロントエンドから送られた JSON マップを内部アクションへ変換 |
| `handle_player_left(game_state, player_id) :: {:ok, game_state}` | 任意 | 対局中に離脱した人を除いて続行する。未実装なら、残り 1 人の勝ちまたは中断になる。**3 人以上のゲームでは実装を推奨** |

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

### 実装時のポイント
- **純粋関数として保つ**: ゲームモジュール内ではプロセスや PubSub を意識せず、入力の `game_state` から新しい `game_state` を返す純粋な状態遷移として実装してください。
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
2. [`CaissaWeb.RoomLive`](../lib/caissa_web/live/room_live.ex) で以下を必要に応じて追加します：
   - 新しい操作イベント（例: `handle_event("drop", ...)`）から `Caissa.Room.Manager.perform_action/3` を呼び出す処理
   - サイドバーのプレイヤー表示用ヘルパー（`slot_badge/2`・`role_symbol/1`）

```elixir
Manager.perform_action(socket.assigns.room_id, socket.assigns.player_id, action)
```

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
`@games` に追加したゲームは REST API (`GET /api/games`) だけでなく、LiveView のロビー画面（`/`）のゲーム選択にも自動で表示されます。LiveView 上でも遊べるようにしたい場合は Step 4（`GameBoards` / `RoomLive`）もセットで実装してください。

---

## 追加完了前のチェックリスト

- [ ] `Caissa.Game.Behaviour` の 4 つの必須コールバック（+ `metadata/0`, 外部 API 用に `serialize_state/1`, `parse_action/1`）を実装した
- [ ] `lib/caissa/games.ex` の `@games` に追加した
- [ ] `test/caissa/games/` にユニットテストを追加した
- [ ] （LiveView 対応する場合）`CaissaWeb.GameBoards` と `CaissaWeb.RoomLive` に対応し、LiveView テストを追加した
- [ ] `mix precommit` を実行し、コンパイル警告ゼロ・フォーマット済み・全テスト通過を確認した
