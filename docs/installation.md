# 組み込みの詳細

Caissa は、Phoenix のアプリに組み込むライブラリです。初めての場合は [はじめてのゲーム作り](tutorial.md) を読んでください。ここでは、組み込みで変わる箇所と、設定の一覧を説明します。

- 必要なもの: Elixir 1.17 以上、Phoenix 1.8、esbuild（`mix phx.new` の標準構成）
- Tailwind CSS などの CSS の道具は不要です。使っているアプリにも、そのまま組み込めます
- 対応するブラウザ: Chrome / Edge 123、Safari（iOS を含む）17.5、Firefox 121 以降（CSS の入れ子、`light-dark()`、`:has()` を使います）
- データベースは不要です。部屋はメモリ上にあります。サーバーを止めると消えますが、[残すこともできます](#再起動しても対局を続ける)

## `mix caissa.install` が行うこと

`mix.exs` に `{:caissa, github: "Nagatani/Caissa", tag: "v0.4.0"}` を足して `mix deps.get` を実行したあと、`mix caissa.install` を実行します。ロビーの場所は `--path /play` のように変えられます（既定は `/games`）。

`tag:` は使う版です。[リリースの一覧](https://github.com/Nagatani/Caissa/releases) から選びます。公開前の最新の変更を試すときは、代わりに `branch: "main"` と書きます。

変更するのは次の5か所です。形が違っていて編集できないファイルは触らずに、足す内容を表示します。手作業で組み込む場合も、同じ変更をしてください。

| ファイル | 変更 |
| --- | --- |
| `lib/<アプリ>_web/router.ex` | `import CaissaWeb.Router` と、`:browser` を通した `caissa_live "/games"` |
| `assets/js/app.js` | `import * as caissa from "caissa"` と、`LiveSocket` の `params: () => ({_csrf_token: csrfToken, ...caissa.params()})`、`hooks: {...colocatedHooks, ...caissa.hooks}` |
| `config/config.exs` | ゲームの一覧 `config :caissa, :games, [...]` |
| `.formatter.exs` | `import_deps` に `:caissa` |
| `config/runtime.exs` または `config/dev.exs` | 盤面を保存したときに、ブラウザを更新する設定 |

## ページのオプション

```elixir
caissa_live "/games",
  title: "Arcade",
  layout: {ArcadeWeb.Layouts, :games},
  on_mount: {ArcadeWeb.UserAuth, :require_authenticated}
```

| オプション | 内容 |
| --- | --- |
| `:title` | 見出しに出す名前 |
| `:layout` | Caissa の見出しの代わりに使う、自分のアプリのレイアウト。`@inner_content` と `@flash` を受け取る |
| `:on_mount` | ログインの確認など、ページを開くときに実行する処理 |
| `:as` | `live_session` の名前。2か所以上に組み込むときに指定する |

## 見た目を変える

Caissa の CSS は、`caissa_live` のパスの下（`/games/caissa-css/`）から配信されます。アプリの CSS には何も足す必要がありません。

色や角丸は CSS の変数になっています。アプリの CSS で `.caissa` に書くと、ロビー、部屋、同梱のゲームにまとめて反映されます。

```css
.caissa {
  --caissa-accent: #0f766e;
  --caissa-accent-text: light-dark(#0f766e, #5eead4);
  --caissa-radius: 0.25rem;
}
```

| 変数 | 内容 |
| --- | --- |
| `--caissa-bg` / `--caissa-surface` / `--caissa-sunken` | ページ、カード、くぼんだ部分の背景 |
| `--caissa-border` / `--caissa-border-strong` / `--caissa-border-width` | 枠線の色、濃い枠線の色、枠線の太さ |
| `--caissa-text` / `--caissa-muted` | 文字、控えめな文字 |
| `--caissa-accent` / `--caissa-accent-hover` / `--caissa-on-accent` / `--caissa-accent-text` | 強調の背景、ポインターを重ねたときの背景、その上の文字、強調の文字 |
| `--caissa-focus` | キーボードで選んでいる部品の輪郭 |
| `--caissa-success-text` / `--caissa-danger-text` | 成功、危険の文字 |
| `--caissa-red` / `-blue` / `-green` / `-yellow` | 席の色 |
| `--caissa-font` / `--caissa-radius` / `--caissa-radius-full` / `--caissa-shadow` | 書体、角丸、ラベルなど両端が丸い部品の角丸、影 |

`light-dark(明るいとき, 暗いとき)` の1つの式で、両方の配色を指定できます。配色はブラウザの設定に従い、`<html data-theme="light">` か `"dark"` があればそちらを優先します。

## 効果音や通知を付ける

部屋の画面は、次のイベントを `window` に送ります。音や通知は、アプリの `app.js` で自由に付けられます。

| イベント | 送られるとき | `event.detail` |
| --- | --- | --- |
| `phx:caissa:turn` | 自分が操作できるようになった | `{}` |
| `phx:caissa:finished` | 対局が終わった | `{result: "win"}`、`"lose"`、`"draw"`、`"over"`（観戦中、または勝敗がつかずに終わったとき） |

```javascript
window.addEventListener("phx:caissa:turn", () => new Audio("/sounds/turn.mp3").play())
```

v0.3.0 以降で使えます。ページを開いた時点の状態では送られません。ブラウザは、そのページで一度も操作していない人には音を鳴らしません。

[Letforge](letforge.md) を使うと、テーマと効果音をまとめて付けられます。

## 外部のクライアントから使う

ブラウザの画面だけを使うなら不要です。JSON の API と WebSocket を公開するには、ルーターとエンドポイントに足します。通信の内容は [外部フロントエンド連携ガイド](external_frontend.md) を参照してください。

```elixir
# lib/arcade_web/router.ex （scope の外）
caissa_api "/api"
```

```elixir
# lib/arcade_web/endpoint.ex （use Phoenix.Endpoint の下）
import CaissaWeb.Endpoint

caissa_socket "/socket"
```

## 設定

すべて省略できます。`:games` 以外は `config/runtime.exs` でも設定できます。

| 設定（`config :caissa, ...`） | 既定 | 内容 |
| --- | --- | --- |
| `games: [モジュール]` | 同梱の6ゲーム | ロビーに出すゲーム。先頭が最初に選ばれる |
| `max_rooms: 数` | 500 | 同時に開ける部屋の数 |
| `max_rooms_per_owner: 数` | 20 | 1つの IP アドレスが同時に開ける部屋の数 |
| `room_create_limit: [limit: 数]` | 20 | 1つの IP アドレスが1分間に作れる部屋の数 |
| `client_ip_header: "x-forwarded-for"` | なし（Fly.io では自動） | プロキシが接続元の IP アドレスを入れるヘッダー |
| `rooms_dir: フォルダ` | なし（保存しない） | [再起動しても対局を続ける](#再起動しても対局を続ける)ための保存先 |
| `bot_delay_ms: ミリ秒` | 700 | ボットが考えているように見せる時間 |
| `allowed_origins: [オリジン]` | `[]`（同じオリジンのみ） | API と WebSocket を使える別サイト |
| `api_key: 文字列` | なし | API と WebSocket に必要な鍵 |
| `api_rate_limit: [limit: 数]` | 60 | 1つの IP アドレスが1分間に API を呼べる回数 |

**プロキシの後ろで動かす場合**は `client_ip_header` を必ず設定してください。設定しないと全員が同じ接続元に見え、部屋を作れる数の上限を全員で分け合うことになります。プロキシ自身が必ず書き込むヘッダーだけを指定してください。それ以外は、利用者が偽装できます。

**サーバーは1台で動かしてください。** 部屋は、それを作ったサーバーのメモリにだけあります。

### 再起動しても対局を続ける

`rooms_dir` にフォルダを指定すると、部屋が変わるたびに保存し、次に起動したときに元へ戻します。ゲーム側のコードは要りません（v0.4.0 以降）。

```elixir
# config/runtime.exs
if config_env() == :prod do
  config :caissa, :rooms_dir, "/data/rooms"
end
```

- 開いていた画面は自動でつながり直し、同じ席に戻ります。1分以内に戻らない人は、通常の切断と同じ扱いです。裏に回っているタブは、表示したときにつながり直します
- 手番などの制限時間は、最後に変化があった時点の残り時間から再開します。止まっていた時間は数えません
- **ゲームのコードを変えて公開すると、そのゲームの対局は引き継がれず、部屋が閉じます。** 古い状態が新しいルールに合わないことがあるためです。画面（`Board`）だけの変更なら引き継ぎます
- 止まっていた時間が、無操作で部屋を閉じるまでの時間（30分）を超えた場合も引き継ぎません

次のことを確認してください。

- 再起動や公開のあとも残るフォルダにします。コンテナの中のフォルダは、公開のたびに消えます
- ファイルには、プレイヤーの名前と、手札などの非公開の情報が入ります。Caissa 以外は読み書きできない、専用のフォルダにします。IP アドレスは保存しません
- `SECRET_KEY_BASE` を変えると、プレイヤーは元の席に戻れません
