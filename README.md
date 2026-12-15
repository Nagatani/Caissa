# Caissa（カイッサ）

Elixir / Phoenix LiveView で構築された、汎用的な対戦型ボードゲーム基盤フレームワークです。  
Erlang VM (BEAM) の強みである **「1対戦ルーム = 1プロセス」**・**耐障害性**・**PubSub によるリアルタイム同期** を活かし、データベース不要・インメモリで高速に動作します。

ゲームルールは `Caissa.Game.Behaviour` として分離されており、リファレンス実装として **三目並べ（Tic-Tac-Toe）** を同梱しています。

---

## 簡易的な使用方法

### 動作環境
- Elixir 1.17 以上（Elixir 1.18 / Erlang/OTP 27〜28 で動作確認済み）
- Phoenix 1.8 / Phoenix LiveView 1.2（`--no-ecto` 構成・DB 不要）

### 1. セットアップとサーバー起動

```bash
# 依存パッケージとアセット（Tailwind CSS / esbuild）のセットアップ
mix setup

# Phoenix サーバーの起動
mix phx.server
```

ブラウザで [`http://localhost:4000`](http://localhost:4000) を開くと対戦ロビーが表示されます。

### 2. リアルタイム対戦の試しかた

1. ロビー画面でプレイヤー名（空欄ならランダム生成）とゲーム種別（`Tic-Tac-Toe (三目並べ)`）を選び、**「ルームを作成して入室」** をクリックします。
2. 対戦ルーム画面の **「招待URLをコピー」** を押し、別タブまたは別ブラウザで同じ URL（`/rooms/:id`）を開きます。
3. 2人目が入室すると自動で対局が開始され、マスをクリックするたびに両方の画面がリアルタイムに同期されます。
4. 決着後は **「もう一度対戦する（リセット）」** で即座に再戦できます。3つ目のタブで開くと自動的に **観戦モード** になります。

### 3. テストとコードチェック

```bash
# 全テスト実行
mix test

# コンパイル警告チェック・フォーマット・全テストを一括実行
mix precommit
```

---

## ドキュメント

- [アーキテクチャ設計 (`docs/architecture.md`)](docs/architecture.md)  
  スーパービジョンツリー、各 OTP モジュールの責務、ルームのライフサイクル、無操作タイムアウトによるメモリ解放、PubSub 同期の仕組みを解説しています。
- [新しいボードゲームの追加ガイド (`docs/adding_a_game.md`)](docs/adding_a_game.md)  
  オセロやチェスなどの別ゲームを `Caissa.Game.Behaviour` で実装し、レジストリ登録・テスト・LiveView UI へ組み込むまでの具体的な手順をまとめています。
- [外部フロントエンド連携ガイド (`docs/external_frontend.md`)](docs/external_frontend.md)  
  Caissa をヘッドレスな対戦バックエンドとして利用するための REST JSON API / Phoenix Channels (WebSocket) 仕様と、ビルド不要の単一 HTML/JS サンプル（[`examples/vanilla_client.html`](examples/vanilla_client.html)）の使い方を解説しています。
- [Fly.io デプロイガイド (`docs/deploy_flyio.md`)](docs/deploy_flyio.md)  
  DB 不要・1コンテナ構成で LiveView 画面と外部フロントエンド向け API/WebSocket を Fly.io に同時公開する手順と推奨設定をまとめています。
