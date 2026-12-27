# Caissa（カイッサ）

Elixir / Phoenix で構築された、汎用的なターン制ボードゲーム基盤フレームワークです。  
Erlang VM (BEAM) の強みである **「1対戦ルーム = 1プロセス」**・**耐障害性**・**PubSub によるリアルタイム同期** を活かし、データベース不要・インメモリで高速に動作します。

ゲームルールは `Caissa.Game.Behaviour` として完全に分離されており、**Phoenix LiveView のフルスタック対戦アプリ**としても、**外部フロントエンド（HTML/JS・React・Vue・モバイルアプリ等）向けのヘッドレス対戦バックエンド（REST API + WebSocket）**としても利用できます。

---

## 同梱サンプルゲーム

| ゲーム | `game_id` | 概要 |
| --- | --- | --- |
| **Tic-Tac-Toe（三目並べ）** | `tic_tac_toe` | 3×3 盤面のリファレンス実装 |
| **Reversi（オセロ）** | `reversi` | 8×8 盤面・合法手ガイド・自動パス・石数カウント対応 |
| **Chess（チェス）** | `chess` | 8×8 盤面・チェック/チェックメイト・キャスリング・アンパッサン・プロモーション対応 |
| **Connect Four（四目並べ）** | `connect_four` | 7列×6段・重力落下・4連判定対応 |
| **Color Reversi（4色リバーシ）** | `color_reversi` | **2〜4人**・制限時間・途中離脱・順位に対応。手番制で3人以上のゲームの手本 |
| **Number Pick（数字選び）** | `number_pick` | **3〜6人・同時手番**・制限時間・非公開情報に対応。同時に操作するゲームの手本 |

---

## 外部フロントエンド実装サンプル

Caissa をバックエンド API / WebSocket サーバーとして利用する、HTML/JS のみの外部フロントエンドサンプルを用意しています。

- **別リポジトリ（HTML/JS フロントエンド実装例）**: [Nagatani/Caissa-front-sample](https://github.com/Nagatani/Caissa-front-sample)
  - ライブデモ（GitHub Pages）: https://nagatani.github.io/Caissa-front-sample/
- **リポジトリ同梱の最小単一ファイル版**: [`examples/vanilla_client.html`](examples/vanilla_client.html)（依存ゼロ・ビルド不要）

※ Caissa 本体の LiveView 画面と外部 HTML/JS クライアントは同じルームプロセスを共有するため、同じルーム ID でそのままクロス対戦できます。

---

## ゲーム基盤としての 2 つの使い方

1. **フルスタック（Phoenix LiveView）で使う**
   - `mix caissa.gen.game` で作った雛形の、ルールと盤面の2ファイルを書き換えるだけで、リアルタイム対戦・観戦・再戦まで揃った Web アプリを構築できます。
2. **ヘッドレス対戦バックエンド（REST JSON API + Phoenix Channels）として使う**
   - ゲームモジュールに `serialize_state/1` と `parse_action/1` を実装すると、`GET /api/games`・`POST /api/rooms`・WebSocket（`"lobby"` / `"room:<id>"`）経由で任意のフロントエンドから対戦できます。
   - 本番環境では同一オリジン・ホワイトリスト制御（`CAISSA_ALLOWED_ORIGINS`）、同時ルーム数上限（`CAISSA_MAX_ROOMS`）、IP レート制限、署名付き再接続トークン（`reconnect_token`）、任意 API キー認証（`CAISSA_API_KEY`）を標準装備しています。

---

## クイックスタート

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

1. ロビー画面でプレイヤー名（空欄ならランダム生成）とゲーム種別を選び、**「ルームを作成して入室」** をクリックします。
2. 対戦ルーム画面の **「招待URLをコピー」** を押し、別タブまたは別ブラウザで同じ URL（`/rooms/:id`）を開きます。
3. 満員になると自動で対局が始まり、全員の画面がリアルタイムに同期されます。人数に幅があるゲームでは、最小人数が揃えばホスト（最初に入室した人）が開始できます。
   - 人数が足りないときは、ホストが **「ボットを追加」** で席を埋められます。1人でも試せます（ボットは置ける手からランダムに選びます）。
4. 決着後は **「もう一度対戦する（リセット）」** で再戦できます。対局中に開くと自動的に **観戦モード** になります。

### 3. テストと事前チェック

```bash
# 全テスト実行
mix test

# コンパイル警告チェック・フォーマット・全テストを一括実行（PR 前の推奨コマンド）
mix precommit
```

---

## ドキュメント（目的別ガイド）

ゲーム基盤として Caissa を導入・拡張・運用するためのドキュメントです。目的にあわせて参照してください。

| やりたいこと | ドキュメント | 内容 |
| --- | --- | --- |
| **全体の仕組みを理解する** | [アーキテクチャ設計 (`docs/architecture.md`)](docs/architecture.md) | スーパービジョンツリー、OTP モジュール責務、ルームライフサイクル、無操作タイムアウト解放、PubSub 同期設計 |
| **はじめてゲームを作る** | [はじめてのゲーム作り（30分） (`docs/tutorial.md`)](docs/tutorial.md) | 雛形の作成から、ルール、盤面、テスト、公開まで |
| **ゲーム作りの機能を調べる** | [ゲーム作りのガイド (`docs/adding_a_game.md`)](docs/adding_a_game.md) | ルールと盤面のコールバック、制限時間・同時手番・非公開情報・ボット、CI の注意点 |
| **別フロントエンド（HTML/JS 等）から使う** | [外部フロントエンド連携ガイド (`docs/external_frontend.md`)](docs/external_frontend.md) | REST JSON API・Phoenix Channels プロトコル仕様、JSON スキーマ、`Caissa-front-sample` 連携、オリジン/API キー制御 |
| **クラウド（Fly.io）へ公開する** | [Fly.io デプロイガイド (`docs/deploy_flyio.md`)](docs/deploy_flyio.md) | DB 不要・1コンテナ構成での公開手順、`/health` チェック、無料枠向け `fly.toml`・環境変数設定 |
| **セキュリティ方針を確認する** | [セキュリティポリシー (`SECURITY.md`)](SECURITY.md) | サポート対象、脆弱性報告手順（Private Vulnerability Reporting）、搭載セキュリティ機能一覧 |

---

## ライセンス

このプロジェクトは [MIT License](LICENSE) の下で公開されています。
