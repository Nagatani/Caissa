# 外部フロントエンド連携ガイド（REST API & Phoenix Channels）

Caissa は Phoenix LiveView UI を同梱していますが、コアエンジン（`Caissa.Room.*` / `Caissa.Game.Behaviour`）は UI から完全に独立しています。  
**REST JSON API** と **Phoenix Channels (WebSocket)** を通じて、素の HTML/JS・React・Vue・モバイルアプリ・ゲームエンジンなど、任意の外部フロントエンドのバックエンドとして利用できます。

同じ `Caissa.Room.Server` プロセスと `Phoenix.PubSub` を共有するため、**Caissa 本体の LiveView 画面のプレイヤーと、外部 HTML/JS クライアントのプレイヤーが同じルームでリアルタイム対戦**することも可能です。

---

## 全体構成

```mermaid
flowchart LR
    Ext["外部フロントエンド\n(HTML/JS, React, Vue 等)"]
    REST["REST JSON API\n(/api/games, /api/rooms)"]
    WS["Phoenix Channels\n(ws://.../socket/websocket)"]
    Ser["CaissaWeb.RoomSerializer"]
    Core["Caissa.Room.Manager\n/ Room.Server / PubSub"]

    Ext -->|HTTP fetch| REST
    Ext <-->|WebSocket v2| WS
    REST --> Ser
    WS --> Ser
    Ser --> Core
```

---

## 1. REST JSON API リファレンス

ベースパス: `/api`（`CaissaWeb.Plugs.CORS` により CORS ヘッダおよび `OPTIONS` プリフライトに対応）

| メソッド | パス | 説明 | レスポンス例 |
| --- | --- | --- | --- |
| `GET` | `/api/games` | 登録済みゲーム一覧を取得 | `200 {"games": [...]}` |
| `GET` | `/api/rooms` | 稼働中ルーム一覧を取得 | `200 {"rooms": [...]}` |
| `POST` | `/api/rooms` | 新規ルームを作成 | `201 {"room_id": "A7K2M9", "room": {...}}` |
| `GET` | `/api/rooms/:id` | 指定ルームの現在状態を取得 | `200 {"room": {...}}` / `404 {"error": "room_not_found"}` |

### ルーム作成の例 (`POST /api/rooms`)

```bash
curl -X POST http://localhost:4000/api/rooms \
  -H "Content-Type: application/json" \
  -d '{"game_id": "tic_tac_toe"}'
```

レスポンス (`201 Created`):

```json
{
  "room_id": "A7K2M9",
  "room": {
    "room_id": "A7K2M9",
    "game_id": "tic_tac_toe",
    "game_name": "Tic-Tac-Toe (三目並べ)",
    "game_description": "3×3の盤面で縦・横・斜めに3つ揃えるクラシック対戦ゲーム",
    "status": "waiting",
    "min_players": 2,
    "max_players": 2,
    "host_id": null,
    "can_start": false,
    "players": [],
    "game_result": null,
    "active_players": [],
    "timers": [],
    "game_state": null,
    "created_at": "2026-12-14T02:00:00.000000Z"
  }
}
```

---

## 2. Phoenix Channels (WebSocket) リファレンス

エンドポイント: `ws://localhost:4000/socket/websocket?vsn=2.0.0`

### A. ロビーチャンネル (`"lobby"`)

- **Join (`phx_join`)**: ペイロード `{}`
  - 応答: `{"games": [...], "rooms": [...]}`
- **クライアント → サーバー**:
  - `"create_room"`: `{"game_id": "tic_tac_toe"}`
    - 応答: `{"room_id": "A7K2M9", "room": {...}}`
- **サーバー → クライアント (Push)**:
  - `"room_updated"`: `{"room": {...}}`（ルーム作成・参加・状態変化時）
  - `"room_closed"`: `{"room_id": "A7K2M9"}`（タイムアウト等で終了時）

### B. ルームチャンネル (`"room:<room_id>"`)

- **Join (`phx_join`)**:
  - ペイロード: `{"name": "Alice", "reconnect_token": "(再接続時のみ任意)"}`（省略時は新規プレイヤーIDとランダム名をサーバー側で採番）
  - 成功応答:
    ```json
    {
      "player_id": "p_abc123...",
      "reconnect_token": "SFMyNTY...",
      "role_mode": "player",
      "room": { ... }
    }
    ```
    ※ 定員到達後、または対局中に参加した場合は `role_mode: "spectator"`（観戦モード）として入室します。`player_id` のなりすましを防ぐため、再接続にはサーバー発行の署名付き `reconnect_token` のみ受け付けます。
  - 失敗応答: `{"reason": "room_not_found"}`
- **クライアント → サーバー**:
  - `"action"`: ゲーム固有のアクション JSON（三目並べの場合は `{"type": "place", "position": 4}`、`0..8`）
    - 成功応答: `{"room": {...}}`
    - 失敗応答: `{"reason": "not_your_turn" | "cell_already_taken" | "spectator_cannot_act" | ...}`
  - `"start"`: `{}`（最大人数に達する前に開始する。`room.can_start` が `true` のとき、`room.host_id` のプレイヤーのみ実行可）
    - 失敗応答: `{"reason": "not_host" | "not_enough_players" | "game_already_started" | "spectator_cannot_start"}`
  - `"add_bot"`: `{}`（ボットで席を1つ埋める。ホストのみ、対局中以外で実行可。満員になると自動で開始する）
    - 失敗応答: `{"reason": "not_host" | "room_full" | "game_in_progress" | "bots_not_supported" | "bot_unavailable"}`
  - `"remove_bot"`: `{"player_id": "bot_..."}`（ボットを外す。条件は `add_bot` と同じ。ボット以外を指定すると `"not_a_bot"`）
  - `"leave"`: `{}`（席を手放し、観戦に切り替わる。対局中は棄権になる）
  - `"reset"`: `{}`（対局終了後 `status == "finished"` のみ実行可。プレイヤーのみ実行可）
    - 成功応答: `{"room": {...}}`
    - 失敗応答: `{"reason": "game_not_finished" | "spectator_cannot_reset"}`
- **サーバー → クライアント (Push)**:
  - `"room_updated"`: `{"room": {...}}`
  - `"room_closed"`: `{"room_id": "A7K2M9"}`

未定義のイベントには `{"reason": "unknown_event"}` を返します。

#### 切断と再接続
- 接続が切れても席は 1 分間残ります。その間に `reconnect_token` を付けて参加し直すと、同じ席に戻れます。`name` を省略すると、元の名前のままになります。
- 時間内に戻らなければ、待機中は席が空き、対局中は棄権になります。ただし、代打に対応したゲーム（4色リバーシ、数字選び）では、戻るまでボットが代わりに操作します。
- `room.active_players` は、今操作できるプレイヤーの ID の配列です。同時手番のゲームでは複数になります。
- `room.timers` は制限時間の配列です: `[{"name": "turn", "expires_at": "...", "remaining_ms": 12000}]`。残り時間の表示には、端末の時計のずれに影響されない `remaining_ms` を使ってください。
- 非公開情報のあるゲームでは、`room.game_state` の内容が受け取る人によって異なります。ロビーと REST API には、観戦者と同じ公開情報だけが含まれます。
- `room.players[].is_bot` は、ボットなら `true` です。ゲームがボットに対応しているかは、ゲーム一覧の `supports_bots` で分かります。
- `room.players[].presence` は `"connected"` / `"disconnected"`（再接続待ち）/ `"substituted"`（ボットが代打中。戻れば席に復帰できる）/ `"left"`（退出済み）のいずれかです。

### 三目並べ (`tic_tac_toe`) の `game_state` JSON 形式

```json
{
  "board": ["x", null, null, "o", null, null, null, null, null],
  "players": { "x": "p_1", "o": "p_2" },
  "marks_by_player": { "p_1": "x", "p_2": "o" },
  "current_turn": "p_1",
  "current_mark": "x",
  "move_count": 2,
  "last_move": 3,
  "winning_line": null,
  "winner": null
}
```

- `game_result`:
  - 対局中: `{"type": "ongoing"}`
  - 引き分け: `{"type": "draw"}`
  - 勝敗決定: `{"type": "winner", "winner_id": "p_1"}`（相手の棄権による勝利を含む）
  - 順位: `{"type": "ranking", "rankings": [["p_2"], ["p_1", "p_3"]]}`（1 位から順。同じ配列内は同順位）
  - 中断: `{"type": "aborted"}`（離脱により続行できなくなった場合）

---

## 3. JavaScript からの接続例

### 公式 `phoenix` npm パッケージを使う場合（React / Vue / Vite 等）

```javascript
import { Socket } from "phoenix";

const socket = new Socket("ws://localhost:4000/socket");
socket.connect();

const channel = socket.channel("room:A7K2M9", { name: "Alice" });
channel.on("room_updated", ({ room }) => {
  console.log("最新盤面:", room.game_state);
});

channel.join().receive("ok", ({ player_id, role_mode, room }) => {
  console.log("入室完了:", player_id, role_mode, room);
  channel.push("action", { type: "place", position: 4 });
});
```

### ビルド不要の素の HTML/JS サンプルを試す

外部フロントエンド実装のリファレンスとして、2 つのサンプルを用意しています：

- **独立リポジトリ版（HTML/JS フロントエンド構成例）**: [Nagatani/Caissa-front-sample](https://github.com/Nagatani/Caissa-front-sample)
  - ライブデモ（GitHub Pages）: https://nagatani.github.io/Caissa-front-sample/
- **本リポジトリ同梱の単一ファイル版**: [`examples/vanilla_client.html`](../examples/vanilla_client.html)（ブラウザ標準の `fetch` と `WebSocket` のみ・外部ライブラリなし）

ローカルで単一ファイル版を試す場合：
1. Caissa サーバーを起動します：
   ```bash
   (cd server && mix phx.server)
   ```
2. ブラウザで [`examples/vanilla_client.html`](../examples/vanilla_client.html) を直接開きます（2タブで開いて対戦することも、1タブを `http://localhost:4000` の LiveView 画面にしてクロス対戦することもできます）。

---

## 4. 新しいゲームを外部 API に対応させるには

`Caissa.Game.Behaviour` には外部フロントエンド向けの任意コールバックが用意されています。新しいゲームモジュールに以下の 2 つを実装するだけで、REST API と Phoenix Channels の両方へ自動的に対応します。

- `serialize_state(game_state) :: map()`: 内部状態（タプルや整数キーマップ等）を JSON エンコード可能なマップへ変換
- `parse_action(payload :: map()) :: {:ok, action} | {:error, reason}`: クライアントから送られた JSON マップをゲーム内部のアクション形式へ変換

実装例は `lib/caissa/games/tic_tac_toe/game.ex` および `lib/caissa_web/room_serializer.ex` を参照してください。

---

## 5. セキュリティ設定（同一オリジン & ホワイトリスト制御）

以下の環境変数は、このリポジトリの `server/` のものです。自分のアプリに組み込んだ場合は、[組み込みの詳細](installation.md) にある `caissa_api` と `caissa_socket` を足し、同じ内容を `config :caissa` で設定します。

HTTP JSON API（`CaissaWeb.Plugs.CORS`）と WebSocket（`CaissaWeb.UserSocket`）は、共通モジュール [`CaissaWeb.OriginPolicy`](../lib/caissa_web/origin_policy.ex) によって一元的にオリジン検証を行います。

### デフォルト動作（Secure by Default）
- **本番環境 (`prod`) / テスト環境 (`test`)**: `allowed_origins: []`（**同一オリジンのみ許可**）
  - 許可されていない第三者サイトからの HTTP API リクエストは **`403 Forbidden` (`{"error": "origin_not_allowed"}`)** で即時拒否されます（プリフライト `OPTIONS` 含む）。
  - 許可されていないサイトからの WebSocket 接続はハンドシェイク段階で拒否されます。
- **開発環境 (`dev`)**: ローカルの `file://` HTML や別ポートの開発サーバーから試しやすいよう `allowed_origins: :any` になっています（`CAISSA_ALLOWED_ORIGINS` を設定すると開発環境でもホワイトリスト検証を有効化できます）。

### 環境変数によるホワイトリスト設定（`CAISSA_ALLOWED_ORIGINS`）

クラウド環境（Fly.io, Render, Cloud Run 等）へデプロイした際、許可するフロントエンドのオリジンやドメインをカンマ区切りで指定します（再コンパイル不要、`config/runtime.exs` で実行時に読み込み）：

```bash
# 完全一致オリジン・サブドメインワイルドカード・ホスト名指定に対応
CAISSA_ALLOWED_ORIGINS="https://play.example.com,https://*.trusted.example.com"
```

| 指定形式 | 例 | マッチ対象 |
| --- | --- | --- |
| 完全オリジン | `https://play.example.com` | スキーム・ホスト・ポートが一致するもの（デフォルトポート 80/443 は正規化） |
| サブドメインワイルドカード | `https://*.example.com` | `https://app.example.com` など（`https://evil-example.com` は拒否） |
| ホスト名のみ | `trusted.example.com` | ホスト名が完全一致するもの |
| 未設定（本番デフォルト） | *(未設定)* | 同一オリジン（`PHX_HOST`）のみ許可 |

### その他のクラウド運用向けセキュリティ環境変数

| 環境変数 | デフォルト | 説明 |
| --- | --- | --- |
| `CAISSA_MAX_ROOMS` | `500` | 同時稼働できる最大ルーム数。上限到達時は `429 (max_rooms_reached)` を返却（空きルームは5分で自動解放） |
| `CAISSA_MAX_ROOMS_PER_IP` | `20` | 1つの IP が同時に持てるルーム数。REST・WebSocket・LiveView 共通。上限到達時は `max_rooms_per_owner_reached` |
| `CAISSA_ROOM_CREATE_LIMIT` | `20` | 1つの IP が 1 分間に作成できるルーム数。REST・WebSocket・LiveView 共通。超過時は `rate_limit_exceeded` |
| `CAISSA_CLIENT_IP_HEADER` | *(未設定)* | 接続元 IP を読み取るヘッダー名。未設定なら接続元アドレスをそのまま使う。**プロキシ配下では設定が必要**（未設定だと全利用者がプロキシの IP として数えられる）。プロキシが必ず付けるヘッダーだけを指定し、カンマ区切りの場合は最後の値を使う。Fly.io では自動で `fly-client-ip` になる |
| `CAISSA_RATE_LIMIT_MAX_REQUESTS` | `60` | IP 単位の 1 分あたり API リクエスト上限。超過時は `429 (rate_limit_exceeded)` |
| `CAISSA_API_KEY` | *(未設定)* | 設定すると `/api/*` で `Authorization: Bearer <key>` または `x-api-key: <key>`、WebSocket で `?api_key=<key>` を必須化（未認証は `401` / 接続拒否） |

### 4色リバーシ (`color_reversi`) の `game_state` JSON 形式

アクション: `{"type": "place", "position": 0〜63}`

- `board`: 64 要素の配列。値は `"red"` / `"blue"` / `"green"` / `"yellow"` / `"neutral"`（誰のものでもない石）/ `null`
- `order`: 手番の順（対局から抜けた人は含まない）
- `marks_by_player`: プレイヤー ID と色の対応
- `current_turn` / `current_mark` / `valid_moves`: 現在の手番と、置けるマス
- `scores`: 色ごとの石数
- `last_move` / `last_flipped`: 直前に置いたマスと、裏返ったマス
- `skipped_player`: 直前に時間切れで飛ばされた人（なければ `null`）

### 数字選び (`number_pick`) の `game_state` JSON 形式

アクション: `{"type": "pick", "number": 1〜max_number}`（1回につき1度だけ。変更不可）

- `phase`: `"picking"`（選択中）/ `"reveal"`（結果の表示中）/ `"over"`（終了）
- `round` / `rounds` / `max_number`: 現在の回、全体の回数、選べる最大の数字
- `picks`: 選んだ人だけを含む、プレイヤー ID と数字の対応。選択中は、他の人の値が `"hidden"` になる
- `gains` / `scores`: 今回の得点（結果の表示中のみ）と合計点
- `order`: 参加中のプレイヤー（対局から抜けた人は含まない）

### チェス (`chess`) の補足

- アクション: `{"type": "move", "from": 8, "to": 0, "promotion": "queen"}`。`promotion` は `"queen"` / `"rook"` / `"bishop"` / `"knight"` で、省略するとクイーンになります。それ以外は `{"reason": "invalid_promotion"}` になります。
- `end_reason`: `"checkmate"` / `"stalemate"` / `"insufficient_material"` / `"threefold_repetition"` / `"fifty_move_rule"` / `null`。同じ局面が3回現れたときと、駒を取らずポーンも動かさない手が双方50手続いたときは、自動で引き分けになります。
