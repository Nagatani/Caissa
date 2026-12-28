# Fly.io への公開

Caissa はデータベースを使わないため、**1台のマシンだけ**で公開できます。

## 自分のアプリを公開する

[flyctl](https://fly.io/docs/flyctl/install/) をインストールし、アプリのフォルダで実行します。`<名前>` は、Fly.io 上で重ならない名前にします。

```bash
fly auth login
mix phx.gen.release --docker
fly launch --no-deploy --name <名前>
fly secrets set SECRET_KEY_BASE="$(mix phx.gen.secret)"
fly deploy
fly scale count 1
```

`fly launch` でデータベースを勧められたら、不要と答えます。できた `fly.toml` の `[env]` で、`PHX_HOST` が `<名前>.fly.dev` に、`PORT` が `internal_port` と同じ値になっていることを確認してください。

接続元の IP アドレスは、Fly.io では自動で判別します。ほかのサービスでは [`client_ip_header`](installation.md#設定) を設定してください。

### 運用上の注意

- **必ず1台で動かしてください。** 部屋は、それを作ったマシンのメモリにだけあります。2台以上にすると、招待された人が別のマシンにつながり、部屋が見つからないことがあります。
- マシンが止まるか、新しい版を公開すると、対局中の部屋は消えます。[ボリュームに保存する](#公開しても対局を続ける)と、続きから遊べます。`auto_stop_machines` を有効にすると、アクセスがない間に止まります。

### 公開しても対局を続ける

Fly.io のボリューム（有料。料金は [公式の料金表](https://fly.io/docs/about/pricing/) を参照）に部屋を保存します。リージョンは `fly.toml` の `primary_region` と同じにします。

```bash
fly volumes create caissa_data --region nrt --size 1
```

`fly.toml` に足して、[`rooms_dir`](installation.md#再起動しても対局を続ける) に `/data/rooms` を設定します。

```toml
[mounts]
  source = 'caissa_data'
  destination = '/data'
```

公開したら、ログに `could not save room` や `could not restore rooms` が出ていないことを確認してください。

---

## このリポジトリのサーバーを公開する

`server/` は、API と WebSocket も公開する、すぐに動くサーバーです。リポジトリのルートの [`Dockerfile`](../Dockerfile) と [`fly.toml`](../fly.toml) を使います。`app` と `PHX_HOST` を自分のものに変えてから、ルートで実行します。

```bash
fly launch --no-deploy
fly secrets set SECRET_KEY_BASE="$(openssl rand -base64 48)"
fly deploy
fly scale count 1
```

次の環境変数で設定できます。

| 環境変数 | 内容 |
| --- | --- |
| `CAISSA_ALLOWED_ORIGINS` | API と WebSocket を使える別サイト。カンマ区切り。未設定なら同じオリジンのみ |
| `CAISSA_API_KEY` | API と WebSocket に必要な鍵 |
| `CAISSA_MAX_ROOMS` | 同時に開ける部屋の数 |
| `CAISSA_MAX_ROOMS_PER_IP` | 1つの IP アドレスが同時に開ける部屋の数 |
| `CAISSA_ROOM_CREATE_LIMIT` | 1つの IP アドレスが1分間に作れる部屋の数 |
| `CAISSA_RATE_LIMIT_MAX_REQUESTS` | 1つの IP アドレスが1分間に API を呼べる回数 |
| `CAISSA_ROOMS_DIR` | 部屋を保存するフォルダ。設定すると、再起動のあとも対局が続く |
| `CAISSA_CLIENT_IP_HEADER` | プロキシが接続元の IP アドレスを入れるヘッダー（Fly.io では不要） |

公開したら `/health` が `{"status":"ok"}` を返すこと、2つのタブで対局できることを確認します。

### 自動デプロイ（GitHub Actions）

`main` へ push すると、`.github/workflows/ci.yml` がテストと監査を実行し、**すべて成功した場合だけ** Fly.io へデプロイします（リポジトリのシークレット `FLY_API_TOKEN` が必要です）。

デプロイすると対局中のルームが失われるため、`docs/`・`examples/`・テスト・`.github/`・Markdown・`LICENSE` だけの変更ではデプロイしません。

それ以外の変更でも、誰かが対局している間は、終わるまで最大30分待ってからデプロイします（[`wait_for_matches.sh`](../.github/scripts/wait_for_matches.sh)）。30分たっても終わらない場合と、対局中か確認できない場合（`CAISSA_API_KEY` を設定しているときなど）は、そのままデプロイします。待たずに公開したいときは、手元で `fly deploy` を実行します。

新しい版が起動しないか、`/health` に応答しない場合は、直前まで動いていた版と設定へ自動で戻します（[`deploy.sh`](../.github/scripts/deploy.sh)）。このとき、ジョブは失敗と表示されます。戻るまでの数分間は、サイトが止まります。手元で `fly deploy` を実行した場合は戻りません。
