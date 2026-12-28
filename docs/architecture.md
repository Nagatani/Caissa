# Caissa アーキテクチャ設計

Caissa（カイッサ）は、Erlang VM (BEAM) の軽量プロセス・耐障害性・PubSub によるリアルタイム同期を最大限に活かす、ボードゲーム用のライブラリです。

## 設計思想

- **1対戦ルーム = 1プロセス**: 各対戦ルームは独立した `GenServer` (`Caissa.Room.Server`) として動作し、データベースを介さずメモリ上で高速に状態を保持します。あるルームで障害が発生しても他のルームへ波及しません。
- **コアエンジンとゲームルールの分離**: ルーム管理・プレイヤー参加・ターン進行・PubSub ブロードキャストなどの共通基盤は特定のゲームに依存せず、個別ゲームは `Caissa.Game.Behaviour` を実装する形でプラグイン的に追加できます。
- **LiveView によるリアルタイム同期**: 追加のフロントエンド JS フレームワークを使わず、Phoenix LiveView と `Phoenix.PubSub` のみでロビー一覧・盤面・観戦画面をリアルタイム同期します。

---

## スーパービジョンツリーとモジュール構成

```mermaid
flowchart TD
    App["Caissa.Supervisor (:one_for_one)"]
    PubSub["Phoenix.PubSub (Caissa.PubSub)"]
    Reg["Caissa.Room.Registry (:unique)"]
    Sup["Caissa.Room.Supervisor (DynamicSupervisor)"]
    R1["Caissa.Room.Server (room_id: A7K2M9)"]
    R2["Caissa.Room.Server (room_id: B3N8P1)"]
    Rn["Caissa.Room.Server (...)"]

    App --> PubSub
    App --> Reg
    App --> Sup
    Sup --> R1
    Sup --> R2
    Sup --> Rn
```

これらは `:caissa` アプリケーションとして、組み込み先のアプリより先に起動します。画面と通信は、組み込み先のエンドポイントが受け持ちます。

```mermaid
flowchart LR
    Browser["ブラウザ"] --> Endpoint
    Client["外部クライアント"] --> Endpoint
    subgraph 組み込み先のアプリ
        Endpoint["MyAppWeb.Endpoint"] --> Router["MyAppWeb.Router"]
        Games["ゲーム (MyGames.*)"]
    end
    subgraph Caissa
        Live["LobbyLive / RoomLive"] --> Manager["Caissa.Room.Manager"]
        API["JSON API / Channels"] --> Manager
        Manager --> Room["Caissa.Room.Server"]
    end
    Router -- caissa_live --> Live
    Router -- caissa_api --> API
    Endpoint -- caissa_socket --> API
    Room --> Games
```

このリポジトリの `server/` も、同じ方法でライブラリを使うアプリの1つです。

### コアモジュールの責務

| モジュール | ファイル | 責務 |
| --- | --- | --- |
| `Caissa.Game.Behaviour` | `lib/caissa/game/behaviour.ex` | すべてのゲームルールが実装する共通インターフェース |
| `Caissa.Games` | `lib/caissa/games.ex` | `config :caissa, :games` に書かれたゲームモジュールの一覧・起動時の検査・文字列IDからの安全な解決・人数バリデーション |
| `Caissa.Games.TicTacToe` | `lib/caissa/games/tic_tac_toe/game.ex` | `Behaviour` のリファレンス実装（3×3 三目並べ） |
| `CaissaWeb.GameBoard` | `lib/caissa_web/game_board.ex` | ゲームごとの盤面（`<ゲーム>.Board`）の Behaviour と補助関数 |
| `CaissaWeb.Stylesheet` | `lib/caissa_web/stylesheet.ex` | 共通の CSS（`stylesheet.css`）と各ゲームの `board.css` を配信する。組み込み先の CSS の構成に左右されない |
| `CaissaWeb.Router` | `lib/caissa_web/router.ex` | 組み込み先のルーターに、画面（`caissa_live`）と API（`caissa_api`）を足すマクロ |
| `CaissaWeb.Endpoint` | `lib/caissa_web/endpoint.ex` | 組み込み先のエンドポイントに、外部クライアント用の WebSocket を足すマクロ（`caissa_socket`） |
| `Caissa.Room.Registry` | `lib/caissa/room/registry.ex` | 文字列 `room_id` と `Caissa.Room.Server` の PID を 1対1 で紐づけるユニーク Registry |
| `Caissa.Room.Supervisor` | `lib/caissa/room/supervisor.ex` | ルームプロセスを動的生成・監視する `DynamicSupervisor` |
| `Caissa.Room.Server` | `lib/caissa/room/server.ex` | 個別ルームの状態管理・席と接続の管理・タイムアウト制御・PubSub ブロードキャストを担う状態機械（`:gen_statem`） |
| `Caissa.Room.Store` | `lib/caissa/room/store.ex` | ルームの状態をファイルに保存し、起動時に復元する（`rooms_dir` を設定したときだけ） |
| `Caissa.Room.Manager` | `lib/caissa/room/manager.ex` | LiveView 等から呼び出す公開ファサード API（作成・参加・開始・アクション・退出・再戦・一覧・購読） |

---

## ルームのライフサイクルと自動メモリ解放

`Caissa.Room.Server` は `:gen_statem` による状態機械です。

```mermaid
stateDiagram-v2
    [*] --> waiting: ルーム作成 (Manager.create_room)
    waiting --> playing: 満員になる、またはホストが開始 (Manager.start_game)
    playing --> playing: 有効なアクション (check_status == :ongoing)
    playing --> finished: 勝敗決定・引き分け・離脱による終了
    finished --> playing: 再戦 (Manager.reset_room)
    waiting --> [*]: 無操作タイムアウト
    playing --> [*]: 無操作タイムアウト
    finished --> [*]: 無操作タイムアウト
```

### 対局の開始
- 最大人数に達すると自動で開始します。2人固定のゲームは、2人目の参加で始まります。
- 最小人数以上が揃うと、**ホスト**（最も早く席に着いた人）が開始できます。ホストが抜けると、次の人に引き継がれます。
- 対局中に来た人は `:game_in_progress` となり、観戦モードで入室します。

### 席と接続
プレイヤーが持つのは「席」で、画面を表示している LiveView / Channel のプロセスは、その席への「接続」です。

- `Manager.join_room(room_id, player, connection: self())` で接続すると、ルームがそのプロセスを監視します。
- 接続がすべて切れても、席は `disconnect_timeout_ms`（デフォルト 1 分）の間残り、`presence` が `:disconnected` になります。
- 戻らなければ席を手放します（`Manager.leave_room/2` で退出した場合も同じです）。ただし、対局中の切断でボットの代打を選んだゲームでは、席を残してボットが操作します。
  - 待機中: 席が空く
  - 対局中: ゲームが `handle_player_left/2` を実装していれば続行を任せる。なければ、残り 1 人ならその人の勝ち、2 人以上なら `:aborted`（中断）
  - 終局後: 結果表示のため `:left` として残り、次の参加者か再戦の開始時に一覧から外れる
- `player_id` は公開情報なので、席に戻るには署名付きトークン（`CaissaWeb.Seat`）が必要です。LiveView ではタブごとの `sessionStorage` に保存するため、リロードでは同じ席に戻り、別タブなら別のプレイヤーとして参加できます。

### ボット
- ボットは `Caissa.Room.Bot` のプロセスで、LiveView や Channel と同じく席への「接続」として監視されます。操作も `Manager.perform_action/3` を使います。
- ゲームの `bot_actions/2` が返した手から 1 つ選びます。渡すのは本人に見える状態だけです。
- ホストにはならず、人間がいなくなったルームは空室として扱います。ボットの操作では無操作タイムアウトを延長しません。
- 異常終了や、不正な手の繰り返しで止まった場合は切断と同じ扱いになり、猶予のあと棄権します。
- ゲームが `disconnect_policy/0` で `:bot` を選ぶと、切断から戻らない人の席をボットが代打します（`presence: :substituted`）。本人が戻るとその場で席を返し、行き違いで届いたボットの操作は受け付けません。対局が終わるまで戻らなければ退出扱いになります。
- 考えているように見せる待ち時間は `config :caissa, :bot_delay_ms` で変えられます（デフォルト 700 ミリ秒 + 揺らぎ）。

### 障害の分離
- ゲームモジュールで例外が起きた場合や、戻り値が不正だった場合は、ルームが捕捉して `{:error, :game_error}` を返します。盤面は直前の状態のままです。
- ルームは `restart: :temporary` で、異常終了しても再起動しません。再起動の回数がスーパーバイザーの上限に数えられ、無関係なルームまで終了するのを防ぐためです。異常終了時は `:room_closed` を通知します。

### サーバーの再起動をまたぐ復元
- `config :caissa, :rooms_dir` を設定すると、`Caissa.Room.Store` がルームの変化のたびに、1ルーム1ファイルで状態を保存します。操作の履歴ではなく状態を残すので、乱数や時刻を使うゲームもそのまま戻せます。
- 保存は、変化を配信して応答する前に行います。別名で書いてから置き換えるため、途中で止まっても壊れたファイルは残りません。保存に失敗した場合は、ログに残して対局を続けます。
- 起動時は、エンドポイントより先に復元します。プレイヤーは切断中として扱い、`disconnect_timeout_ms` の間に戻るのを待ちます。ボットは起動し直します。
- ゲームのモジュールが保存時と違う、無操作タイムアウトより古い、読めない、のいずれかなら復元せずに消します。

### 無操作タイムアウトの仕組み
- 参加・アクション・リセットが**成功する**たびにタイマー（デフォルト 30 分、`idle_timeout_ms` オプションで変更可能）をリセットします。拒否された操作（満員時の参加や手番外の操作など）では延長されません。
- プレイヤーが 1 人もいないルームには、短い `empty_timeout_ms`（デフォルト 5 分）が適用されます。最初の 1 人が参加した時点で `idle_timeout_ms` に切り替わります。
- 無操作のままタイムアウトすると、以下の順序で安全に終了します：
  1. `Registry.unregister/2` で即座に登録を解除
  2. `"caissa:room:#{room_id}"` と `"caissa:lobby"` トピックへ `{:room_closed, room_id}` をブロードキャスト
  3. `{:stop, :normal}` を返して正常終了（メモリが解放される）

---

## PubSub トピックと LiveView 同期

| トピック | 配信されるメッセージ | 購読者 |
| --- | --- | --- |
| `"caissa:lobby"` | `{:room_updated, snapshot}`, `{:room_closed, room_id}` | `CaissaWeb.LobbyLive`, `CaissaWeb.LobbyChannel` |
| `"caissa:room:#{room_id}"` | `{:room_updated, snapshot}`, `{:room_closed, room_id}` | `CaissaWeb.RoomLive`, `CaissaWeb.RoomChannel` |

これらは内部用のトピックです。外部クライアントが参加する Phoenix Channels のトピック（`"lobby"` / `"room:<id>"`）とは、意図的に名前を分けています。Channel プロセスは参加したトピックを自動で購読するため、同じ名前にすると更新が二重に届きます。

### 複数タブ対戦と観戦モード
- `CaissaWeb.RoomLive` は WebSocket 接続時（`connected?(socket)`）に、タブごとに独立した `player_id` を採番します（席のトークンがあれば元の `player_id` に戻ります）。
- そのため、同じブラウザの別タブで同じルーム URL (`/rooms/:id`) を開くだけで 2 人目のプレイヤーとして参加し、対戦を開始できます。
- ルームが定員に達しているか対局中の場合、`Manager.join_room/3` は `{:error, :room_full}` / `{:error, :game_in_progress}` を返し、`RoomLive` は自動的に **観戦モード**（盤面の操作は無効、リアルタイム更新のみ受信）へ切り替えます。
