# Caissa アーキテクチャ設計

Caissa（カイッサ）は、Erlang VM (BEAM) の軽量プロセス・耐障害性・PubSub によるリアルタイム同期を最大限に活かす、汎用的なターン制ボードゲーム基盤フレームワークです。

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
    Endpoint["CaissaWeb.Endpoint"]
    R1["Caissa.Room.Server (room_id: A7K2M9)"]
    R2["Caissa.Room.Server (room_id: B3N8P1)"]
    Rn["Caissa.Room.Server (...)"]

    App --> PubSub
    App --> Reg
    App --> Sup
    App --> Endpoint
    Sup --> R1
    Sup --> R2
    Sup --> Rn
```

### コアモジュールの責務

| モジュール | ファイル | 責務 |
| --- | --- | --- |
| `Caissa.Game.Behaviour` | `lib/caissa/game/behaviour.ex` | すべてのゲームルールが実装する共通インターフェース |
| `Caissa.Games` | `lib/caissa/games.ex` | 利用可能なゲームモジュールの登録・文字列IDからの安全な解決・人数バリデーション |
| `Caissa.Games.TicTacToe` | `lib/caissa/games/tic_tac_toe.ex` | `Behaviour` のリファレンス実装（3×3 三目並べ） |
| `Caissa.Room.Registry` | `lib/caissa/room/registry.ex` | 文字列 `room_id` と `Caissa.Room.Server` の PID を 1対1 で紐づけるユニーク Registry |
| `Caissa.Room.Supervisor` | `lib/caissa/room/supervisor.ex` | ルームプロセスを動的生成・監視する `DynamicSupervisor` |
| `Caissa.Room.Server` | `lib/caissa/room/server.ex` | 個別ルームの状態管理・タイムアウト制御・PubSub ブロードキャストを担う `GenServer` |
| `Caissa.Room.Manager` | `lib/caissa/room/manager.ex` | LiveView 等から呼び出す公開ファサード API（作成・参加・アクション・リセット・一覧・購読） |

---

## ルームのライフサイクルと自動メモリ解放

```mermaid
stateDiagram-v2
    [*] --> waiting: ルーム作成 (Manager.create_room)
    waiting --> playing: 必要人数が揃う (init_state/1 実行)
    playing --> playing: 有効なアクション (check_status == :ongoing)
    playing --> finished: 勝敗決定 or 引き分け
    finished --> playing: 再戦リセット (Manager.reset_room)
    waiting --> [*]: 無操作タイムアウト (:normal 終了)
    playing --> [*]: 無操作タイムアウト (:normal 終了)
    finished --> [*]: 無操作タイムアウト (:normal 終了)
```

### 無操作タイムアウトの仕組み
- `Caissa.Room.Server` は `use GenServer, restart: :transient` で起動されます。
- 参加・アクション・リセットが**成功する**たびにタイマー（デフォルト 30 分、`idle_timeout_ms` オプションで変更可能）をリセットします。拒否された操作（満員時の参加や手番外の操作など）では延長されません。
- プレイヤーが 1 人もいないルームには、短い `empty_timeout_ms`（デフォルト 5 分）が適用されます。最初の 1 人が参加した時点で `idle_timeout_ms` に切り替わります。
- 無操作のままタイムアウトすると、以下の順序で安全に終了します：
  1. `Registry.unregister/2` で即座に登録を解除
  2. `"caissa:room:#{room_id}"` と `"caissa:lobby"` トピックへ `{:room_closed, room_id}` をブロードキャスト
  3. `{:stop, :normal, state}` を返して正常終了（`restart: :transient` のため再起動されずメモリが解放される）

---

## PubSub トピックと LiveView 同期

| トピック | 配信されるメッセージ | 購読者 |
| --- | --- | --- |
| `"caissa:lobby"` | `{:room_updated, snapshot}`, `{:room_closed, room_id}` | `CaissaWeb.LobbyLive`, `CaissaWeb.LobbyChannel` |
| `"caissa:room:#{room_id}"` | `{:room_updated, snapshot}`, `{:room_closed, room_id}` | `CaissaWeb.RoomLive`, `CaissaWeb.RoomChannel` |

これらは内部用のトピックです。外部クライアントが参加する Phoenix Channels のトピック（`"lobby"` / `"room:<id>"`）とは、意図的に名前を分けています。Channel プロセスは参加したトピックを自動で購読するため、同じ名前にすると更新が二重に届きます。

### 複数タブ対戦と観戦モード
- `CaissaWeb.RoomLive` は WebSocket 接続時（`connected?(socket)`）にタブごとに独立した `player_id` を採番します。
- そのため、同じブラウザの別タブで同じルーム URL (`/rooms/:id`) を開くだけで 2 人目のプレイヤーとして参加し、対戦を開始できます。
- ルームが定員に達している場合、`Manager.join_room/2` は `{:error, :room_full}` を返し、`RoomLive` は自動的に **観戦モード**（盤面の操作は無効、リアルタイム更新のみ受信）へ切り替えます。
