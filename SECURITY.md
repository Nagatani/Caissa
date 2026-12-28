# Security Policy

## Supported Versions

セキュリティアップデートは 最新のリリースと `main` ブランチのみを対象としています。

| Branch / Version | Supported |
| --- | --- |
| 最新のリリース | :white_check_mark: |
| `main` (latest) | :white_check_mark: |

## Reporting a Vulnerability

セキュリティ上の脆弱性を発見した場合は、**公開 Issue には投稿せず**、GitHub の **Private Vulnerability Reporting（Security Advisories）** から非公開でご報告ください。

- GitHub リポジトリの **Security** タブ → **Advisories** → **Report a vulnerability**

ご報告の際は、以下の情報を含めていただけると迅速に対応できます：
- 脆弱性の概要と影響範囲
- 再現手順（可能であれば最小の検証コード）
- 想定される修正案（任意）

報告を受領次第、内容を確認のうえ修正および公開方針をご連絡します。

## Security Architecture Notes

Caissa は本番環境において以下のセキュリティ機構を備えています：
- `CaissaWeb.OriginPolicy` による同一オリジン・ホワイトリスト制御（HTTP REST API / WebSocket 共通）
- `CaissaWeb.RateLimiter` による IP 単位のレート制限（API・ルーム作成・WebSocket の認証失敗）
- `CAISSA_MAX_ROOMS` / `CAISSA_MAX_ROOMS_PER_IP` による同時ルーム数上限（全体・IP 単位）
- `CaissaWeb.ClientIP` による接続元 IP の判定（設定したプロキシヘッダーのみ信頼）
- `CaissaWeb.Plugs.ApiAuth` による任意の API キー認証（定数時間比較）
- `Phoenix.Token` による署名付き再接続トークン（`player_id` なりすまし防止）
