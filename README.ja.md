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
