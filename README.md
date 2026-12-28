# Caissa（カイッサ）

Phoenix のアプリに、オンライン対戦のボードゲームを追加するライブラリです。あなたが書くのは、ゲームの**ルール**と**盤面**だけです。

部屋の作成と招待、リアルタイムの同期、制限時間、切断と再接続、観戦、ボット、順位、再戦は Caissa が受け持ちます。手番制と同時手番の両方に対応し、データベースも、CSS や JavaScript のフレームワークも要りません。見た目は素の CSS だけで書かれ、Caissa 自身が配信します。1つの部屋が Erlang VM の1プロセスとして動くため、ある部屋の問題はほかの部屋に影響しません。

**動いている例**: https://caissa.fly.dev

## 使い方

Elixir 1.17 以上と、Phoenix 1.8 のアプリが必要です。

```bash
mix phx.new arcade --no-ecto --no-mailer --no-tailwind
cd arcade
```

`mix.exs` の `deps` の一覧に `{:caissa, github: "Nagatani/Caissa", tag: "v0.3.0"},` を足し、組み込みます。

```bash
mix deps.get
mix caissa.install
mix caissa.gen.game treasure_hunt --players 2..4
mix assets.build
mix phx.server
```

http://localhost:4000/games を開くと、同梱の6つのゲームと、作ったばかりのゲームを遊べます。続きは [はじめてのゲーム作り（30分）](docs/tutorial.md) へ進んでください。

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

Caissa は JSON の API と WebSocket も備えています。これをバックエンドとして使う、HTML/JS のみの外部フロントエンドサンプルを用意しています。

- **別リポジトリ（HTML/JS フロントエンド実装例）**: [Nagatani/Caissa-front-sample](https://github.com/Nagatani/Caissa-front-sample)
  - ライブデモ（GitHub Pages）: https://nagatani.github.io/Caissa-front-sample/
- **リポジトリ同梱の最小単一ファイル版**: [`examples/vanilla_client.html`](examples/vanilla_client.html)（依存ゼロ・ビルド不要）

※ Caissa 本体の LiveView 画面と外部 HTML/JS クライアントは同じルームプロセスを共有するため、同じルーム ID でそのままクロス対戦できます。

---

## Caissa 自体を開発する

| 場所 | 内容 |
| --- | --- |
| `lib/`、`assets/js/caissa.js` | ライブラリ |
| `server/` | ライブラリを使うアプリ。https://caissa.fly.dev で動いているもの |

```bash
mix setup                       # 両方の準備
(cd server && mix phx.server)   # http://localhost:4000
mix precommit                   # 両方の書式・警告・テストを確認
```

新しい版を出すときは、`mix.exs` の `@version` と、文書にある `tag:` の版を同じ番号に変えて `main` にマージし、そのコミットに `v0.3.0` のようなタグを付けて [リリース](https://github.com/Nagatani/Caissa/releases) を作ります。公開したタグは付け替えません。

---

## ドキュメント（目的別ガイド）

| やりたいこと | ドキュメント | 内容 |
| --- | --- | --- |
| **全体の仕組みを理解する** | [アーキテクチャ設計 (`docs/architecture.md`)](docs/architecture.md) | スーパービジョンツリー、OTP モジュール責務、ルームライフサイクル、無操作タイムアウト解放、PubSub 同期設計 |
| **はじめてゲームを作る** | [はじめてのゲーム作り（30分） (`docs/tutorial.md`)](docs/tutorial.md) | 準備から、ルール、盤面、テスト、公開まで |
| **既存のアプリに組み込む・設定を変える** | [組み込みの詳細 (`docs/installation.md`)](docs/installation.md) | `mix caissa.install` の変更点、手作業の手順、ログインや見た目のオプション、設定の一覧 |
| **ゲーム作りの機能を調べる** | [ゲーム作りのガイド (`docs/adding_a_game.md`)](docs/adding_a_game.md) | ルールと盤面のコールバック、制限時間・同時手番・非公開情報・ボット、CI の注意点 |
| **テーマと効果音を付ける** | [Letforge でテーマと効果音を付ける (`docs/letforge.md`)](docs/letforge.md) | UI ライブラリ Letforge の取り込み、色の変数のつなぎ方、手番と勝敗の効果音 |
| **別フロントエンド（HTML/JS 等）から使う** | [外部フロントエンド連携ガイド (`docs/external_frontend.md`)](docs/external_frontend.md) | REST JSON API・Phoenix Channels プロトコル仕様、JSON スキーマ、`Caissa-front-sample` 連携、オリジン/API キー制御 |
| **クラウド（Fly.io）へ公開する** | [Fly.io デプロイガイド (`docs/deploy_flyio.md`)](docs/deploy_flyio.md) | DB 不要・1コンテナ構成での公開手順、`/health` チェック、無料枠向け `fly.toml`・環境変数設定 |
| **セキュリティ方針を確認する** | [セキュリティポリシー (`SECURITY.md`)](SECURITY.md) | サポート対象、脆弱性報告手順（Private Vulnerability Reporting）、搭載セキュリティ機能一覧 |

---

## ライセンス

このプロジェクトは [MIT License](LICENSE) の下で公開されています。
