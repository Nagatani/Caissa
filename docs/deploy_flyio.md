# Fly.io デプロイガイド

Caissa は `--no-ecto`（DB 不要・インメモリ）構成のため、Fly.io 上に **1コンテナのみ** で簡単にデプロイできます。  
1台のマシンで **LiveView 画面**・**REST JSON API**・**別ドメイン HTML/JS からの WebSocket 接続** のすべてを同時に公開できます。

---

## 事前準備（すでにリポジトリへ組み込み済み）

- `GET /health` エンドポイント（[health_controller.ex](../lib/caissa_web/controllers/health_controller.ex)）と `config/prod.exs` の `force_ssl` 除外設定
- 本番リリース用 [`Dockerfile`](../Dockerfile)・[`.dockerignore`](../.dockerignore)・[`rel/overlays/bin/server`](../rel/overlays/bin/server)
- Secure-by-default なオリジン制御・最大ルーム数制限・ETS レート制限・任意 API キー認証

---

## デプロイ手順

### 1. `flyctl` のインストールとログイン

```bash
# macOS (Homebrew)
brew install flyctl

# ログイン
fly auth login
```

### 2. Fly アプリの初期化（`--no-deploy`）

プロジェクトルートで以下を実行します（既存の `Dockerfile` が自動検出されます）：

```bash
fly launch --no-deploy
```

対話プロンプトの推奨選択：
- **Region**: `nrt`（Tokyo）など最寄りリージョン
- **Postgres / Redis**: **不要（No）**
- **Overwrite Dockerfile?**: **No**（リポジトリの `Dockerfile` をそのまま使用）

### 3. `fly.toml` の調整

生成された `fly.toml` を確認し、以下の設定になっているか調整します：

- **内部ポート**: `internal_port = 8080`（または `4000`、`[env]` の `PORT` と一致させる）
- **ヘルスチェック**: `GET /health` を指定
- **自動停止**: 無料枠・低コスト運用では `auto_stop_machines = "stop"` / `min_machines_running = 0`（常時起動したい場合は `1`）
- **メモリ**: `memory = "256mb"`（余裕を持たせるなら `"512mb"`）

```toml
[env]
  PHX_HOST = "your-app-name.fly.dev"
  PORT = "8080"
  CAISSA_MAX_ROOMS = "100"
  CAISSA_RATE_LIMIT_MAX_REQUESTS = "60"

[http_service]
  internal_port = 8080
  force_https = true
  auto_stop_machines = "stop"
  auto_start_machines = true
  min_machines_running = 0

  [[http_service.checks]]
    grace_period = "10s"
    interval = "30s"
    method = "GET"
    timeout = "5s"
    path = "/health"

[[vm]]
  size = "shared-cpu-1x"
  memory = "256mb"
```

### 4. シークレット・許可オリジンの設定

```bash
# SECRET_KEY_BASE を生成して設定（fly launch で未設定の場合）
fly secrets set SECRET_KEY_BASE="$(mix phx.gen.secret)"

# 別ドメインの HTML/JS サイト（GitHub Pages 等）から接続を許可する場合
fly secrets set CAISSA_ALLOWED_ORIGINS="https://your-username.github.io"

# （任意）非ブラウザアクセスを制限したい場合は API キーも設定可能
# fly secrets set CAISSA_API_KEY="$(mix phx.gen.secret 32)"
```

※ `CAISSA_ALLOWED_ORIGINS` を未設定のままにすると、本番環境では **同一オリジン（`https://your-app-name.fly.dev`）のみ許可** されます。

### 5. デプロイ & 1台構成の確定

```bash
# ビルド & デプロイ
fly deploy

# 現在のインメモリ構成では 1 マシン固定にする
fly scale count 1
```

---

## 自動デプロイ（GitHub Actions）

`main` へ push すると、`.github/workflows/ci.yml` がテストと監査を実行し、**すべて成功した場合だけ** Fly.io へデプロイします（リポジトリのシークレット `FLY_API_TOKEN` が必要です）。

デプロイすると対局中のルームが失われるため、`docs/`・`examples/`・`test/`・`.github/`・Markdown・`LICENSE` だけの変更ではデプロイしません。

---

## 公開後の動作確認

1. **ヘルスチェック**: `https://your-app-name.fly.dev/health` → `{"status":"ok"}`
2. **LiveView 画面**: `https://your-app-name.fly.dev/` を 2 タブで開き、三目並べ・オセロ・チェスの対戦を確認
3. **別ドメイン HTML/JS からの接続**:
   - [`examples/vanilla_client.html`](../examples/vanilla_client.html) を GitHub Pages 等に配置し、接続先 URL に `https://your-app-name.fly.dev` を入力して接続
   - LiveView 画面と別ドメイン HTML/JS 画面で同じルーム ID に入り、クロス対戦できることを確認

---

## 運用上の注意点

- **単一マシン制限**: 現在の `Caissa.Room.Registry` / `DynamicSupervisor` はノードローカルなインメモリ管理です。必ず `fly scale count 1`（1台）で運用してください。
- **マシン停止時の状態**: `auto_stop_machines = "stop"` により無アクセスでマシンが停止すると、メモリ上の待機中・対戦中ルームはクリアされます（次回アクセス時に数秒で自動起動します）。
