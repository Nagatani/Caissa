# Letforge でテーマと効果音を付ける

[Letforge](https://github.com/Nagatani/Letforge) は、部品・アイコン・効果音の雰囲気がそろう UI ライブラリです。必要な部品のコードをアプリにコピーして使うので、実行時の依存は増えません。Caissa 本体は Letforge に依存しておらず、使うかどうかはアプリごとに決められます。

caissa.fly.dev（このリポジトリの `server/`）では、画面右下の「見た目と音」から切り替えられます。

対局のイベント（`phx:caissa:turn` など）には、Caissa の v0.2.0 より後の版が必要です。

## 1. コピーする

アプリのフォルダで実行します。コピーには Node.js が必要です。ビルドや本番環境には要りません。

```bash
npx https://nagatani.github.io/Letforge/letforge-0.10.0.tgz add button --format wc --with-sound --dir assets/letforge
```

`--format wc` は Web Components 版です。`<tl-button>` のように、LiveView のテンプレートにそのまま書けます。

## 2. 読み込む

```javascript
// assets/js/app.js
import "../css/letforge.css"
import {startLetforge} from "../letforge/kit/elements"
import "../letforge/web-components/tl-button"

const letforge = startLetforge({initial: {preset: "wa"}, storageKey: "letforge"})

window.addEventListener("phx:caissa:turn", () => letforge.play("reminder"))
window.addEventListener("phx:caissa:finished", ({detail: {result}}) => {
  letforge.play({win: "complete", lose: "incorrect"}[result] || "message")
})
```

テーマは `minimal`、`soft`、`brutal`、`formal`、`classic`、`cyber`、`wa`、`showa` です。`letforge.setPreset("cyber")` で切り替わり、選んだものはブラウザに保存されます。

## 3. 色をつなぐ

Caissa の変数に、Letforge の変数を入れます。

```css
/* assets/css/letforge.css */
@import "../letforge/theme/tokens.css";

.caissa {
  --caissa-bg: var(--tl-bg);
  --caissa-surface: var(--tl-surface);
  --caissa-text: var(--tl-text);
  --caissa-accent: var(--tl-accent);
  --caissa-on-accent: var(--tl-on-accent);
  --caissa-font: var(--tl-font);
  --caissa-radius: var(--tl-radius-md);
}

[data-mode="light"] .caissa {
  color-scheme: light;
}

[data-mode="dark"] .caissa {
  color-scheme: dark;
}
```

全部の変数をつないだ例は [`server/assets/css/app.css`](../server/assets/css/app.css) にあります。

JavaScript から CSS を読み込むと、esbuild が `priv/static/assets/js/app.css` を作ります。`root.html.heex` に足してください。

```heex
<link phx-track-static rel="stylesheet" href={~p"/assets/js/app.css"} />
```

## 知っておくこと

- Letforge は `<html>` の `data-theme` をテーマ名に、`data-mode` を明暗に使います。このとき、Caissa のヘッダーにある明暗の切り替えは自動で隠れます。明暗は `letforge.update({mode: "dark"})` で変えます
- コピーしたファイルを更新するには、同じコマンドをもう一度実行します。自分で編集したファイルは残ります。それも上書きするには `--force` を付けます
- テーマの切り替え欄の作り方は、[`server/assets/js/look.js`](../server/assets/js/look.js) を参考にしてください
