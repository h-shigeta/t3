# t3-form 0.9.3

[English README](README.md)

t3-form は、S 式の木構造（リスト構造）を、行とタブによるインデント、ドット行によって記述するテキスト形式です。特定の評価規則・型・アプリケーションの意味論は規定せず、この版の字句処理は Racket Reader に基づきます。

## 導入 (Racket)

GitHub から取得し、独立した Racket パッケージとしてインストールできます。

```sh
git clone https://github.com/h-shigeta/t3.git
cd t3
```

```sh
raco pkg install --name t3 --copy .
```

Racket で次のように使用します。インデントには実際の TAB 文字を使います。

```racket
#lang racket
(require t3)

(define source "foo a\n\tbar b\n\t. c\n")
(define forest (read-t3 (open-input-string source)))
;; => '((foo a (bar b) c))

(call-with-output-string (lambda (out) (write-t3 forest out)))
;; => "foo a (bar b) c\n"
```

`read-t3-syntax` は構文オブジェクトを返し、`exn:fail:t3?` と `exn:fail:t3-code` で t3 固有のエラーを識別できます。

## ドキュメント

インストール後、`raco docs t3` で英語のScribbleマニュアルを参照できます。マニュアルの原本は `t3.org` に含まれ、`scribblings/t3.scrbl` に生成されます。

## 関連する仕様

インデントによるS式の構造表現には、次のSRFI（Scheme Requests for Implementation）が関連します。

- [SRFI 49: I-expressions](https://srfi.schemers.org/srfi-49/)（2005年）：インデントでS式の入れ子構造を表現する記法。
- [SRFI 110: Sweet-expressions (t-expressions)](https://srfi.schemers.org/srfi-110/)（2013年）：インデントに加え、SRFI 105の中置演算子や一般的な関数呼び出しの記法を組み合わせる。
- [SRFI 119: Wisp](https://srfi.schemers.org/srfi-119/)（2015年）：少数の追加構文要素を用いる記法。行頭のドットによる継続行は、t3-formのドット行と特に類似している。

t3-formは汎用の木構造データ記述形式であり、これらのSRFIの実装や互換レイヤーではありません。
TABのみでインデントを表し、通常の物理行は要素が1個でもリストを生成し、ドット行は親リストへ直接データを追加します。
0.9.3では各datumが1物理行に収まる必要があります。評価規則、中置記法、用途固有の意味論は、利用側の言語・処理系に委ねます。

## 開発と検証

- `t3.org`: Emacs Org-mode による実装原本 (2026-12-23)
- `t3.rkt`: Org Babel で生成される Reader/Writer
- `t3-form-spec-v0.9.3.md`: 仕様書
- `main.rkt`, `info.rkt`: 独立 Racket パッケージ用エントリポイントとメタデータ

```sh
emacs --batch -Q --eval "(require 'org)" --eval "(require 'ob-tangle)" --eval '(org-babel-tangle-file "t3.org")'
raco test t3.rkt
```

`t3.org` 内の旧検証状況は原本の履歴として残しています。今回の実行検証結果は `VALIDATION.md` を参照してください。

## ライセンス

[MIT License](LICENSE)
