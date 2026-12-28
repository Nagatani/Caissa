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
- マシンが止まるか、新しい版を公開すると、対局中の部屋は消えます。`auto_stop_machines` を有効にすると、アクセスがない間に止まります。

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
| `CAISSA_CLIENT_IP_HEADER` | プロキシが接続元の IP アドレスを入れるヘッダー（Fly.io では不要） |

公開したら `/health` が `{"status":"ok"}` を返すこと、2つのタブで対局できることを確認します。

### 自動デプロイ（GitHub Actions）

`main` へ push すると、`.github/workflows/ci.yml` がテストと監査を実行し、**すべて成功した場合だけ** Fly.io へデプロイします（リポジトリのシークレット `FLY_API_TOKEN` が必要です）。

デプロイすると対局中のルームが失われるため、`docs/`・`examples/`・テスト・`.github/`・Markdown・`LICENSE` だけの変更ではデプロイしません。
