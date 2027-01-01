# t3-form 0.9.3 検証記録

実施日: 2026-12-29。環境: Debian GNU/Linux 13 (x86_64), Racket 8.16 [cs], GNU Emacs 30.1。
Racket と Emacs は検証用の一時ディレクトリに取得・展開し、既存のシステムにはインストールしていません。

## 検証結果

| 対象 | 結果 |
| --- | --- |
| 入力資料のハッシュ照合 | 3 ファイル、全て一致 |
| Emacs Org Babel tangle | 7 コードブロックを生成、成功 |
| tangle 生成物と 2026-12-23 の Racket 納品版 | バイト単位で完全一致 |
| 元の Racket テストスイート | **254 / 254 成功** |
| 独立パッケージ（新規インストール） | コンパイル・セットアップ成功 |
| インストール後のテストスイート再実行 | **254 / 254 成功**（同じスイートを再実行） |
| 別の利用側プログラム: `(require t3)` | **5 / 5 成功** |
| 配布候補ZIPを展開して新規インストール後に全テスト | **259 / 259 成功** |

### テストの範囲

既存の 254 件は、通常行・ドット行・深いインデントの中間補完・空行とコメント・複数トップレベルフォーム・TAB の字句制約・E001〜E006 のエラー・UTF-8・ソース位置情報・Reader 設定・Writer の妥当性検査および 100 件の固定シード付き構造往復テストを含みます。別の利用側プログラムでは、インストール済みパッケージの公開 API、読み込み、出力、Syntax Object の内容とソース名、タブ区切りの診断を確認しました。

### 実行結果（要約）

```text
Tangled 7 code blocks from t3.org
GNU Emacs 30.1
cmp: exit 0 (byte-identical)

raco test: (submod (file "t3.rkt") test)
254 tests passed

raco pkg show t3 (before): [none]
raco pkg install --scope user --name t3 --copy --deps fail <local candidate>
raco setup: version: 8.16
raco setup: ... making: <pkgs>/t3
raco setup: ... post-installing collections
exit 0

raco test --direct -p t3
254 tests passed

raco test --direct tests/smoke.rkt
consumer: (require t3), Reader, Writer, Syntax Object and diagnostics OK
5 tests passed
```

※ 検証環境では非標準ディレクトリに展開した Racket を使用しました。初回の `raco test -p t3` は子プロセスがその設定を引き継がず、標準ライブラリ `racket/base` を解決できない環境由来のエラーになりました。同一 Racket で `--direct` を指定した再試験は成功。通常インストール済みの OS での別途確認は未実施です。

## 入力と無変更の確認

SHA-256:

```text
8b1cbea0cef4a26262c9dd182711caeba3de3292af3a5ebe74c49f9e1951490f  t3.org
1acda57ce69c157079f873d94f64f858cd7dc9455d649bae674351e5e4de2a29  t3.rkt
2ffe82b4a0c18886b48fc008decf7f5da81f4f45551043ae80f62279c6a51bcd  t3-form-spec-v0.9.3.md
```

原本・仕様・生成コードは無変更です。追加は独立パッケージメタデータ、エントリポイント、README、検証記録、公開 API のスモークテスト、ビルド生成物の除外設定のみです。

## 残る検証・今後の作業
- Racket の他バージョン、Windows/macOS、特殊な Racket Reader 組み合わせの検証は未実施。
- Racket パッケージカタログの登録および GitHub リリースタグ作成は未実施。
- ヒアドキュメント等の将来拡張は今回の検証・候補版には含めません。

本版は t3-form の初期公開用であり、他プロジェクトから独立した最小実装です。

## ドキュメント追加時の再検証（2026-12-29）

- 英語READMEとScribbleマニュアルを `t3.org` の末尾に追加。日本語READMEは `README.ja.md` に保存。
- Emacs 30.1で9ブロックをtangleし、`t3.rkt` が初回公開版とバイト単位で一致、READMEとScribbleソースが生成原本と一致することを確認。
- Racket 8.16の新しいユーザーパッケージ領域でインストールと `raco setup` によるマニュアルHTML生成が成功。
- `raco test --direct -p t3`: **259 / 259 成功**。
- `raco scribble --html --dest doc scribblings/t3.scrbl` に相当する単独HTML生成も成功。
- READMEのツリー例、Syntax Object例、E006の例を実行し、期待する結果と一致。

検証環境は標準Racketの生成済みドキュメント索引を持たないため、
標準ライブラリへの相互参照には警告が出た。パッケージ組み込みのHTMLでは
t3自身のAPI定義および内部リンクを確認済み。初回公開後のこの更新では
Reader/Writerの実装、テスト、仕様、バージョン番号を変更していない。

## 関連仕様の追記（2027-01-01）

- SRFI 49・110・119との共通点と相違点を日英READMEとScribbleに追記。日本語READMEもOrg原本から生成するよう統合。
- Emacs 30.1で10ブロックをtangleし、Reader/Writerが前版とバイト一致、日英README・Scribbleが生成原本と一致することを確認。
- Racket 8.16の新規ユーザーパッケージ領域でインストール、`raco setup --pkgs t3` と `raco test --direct -p t3` が成功（**259 / 259**）。
- パッケージ組み込み・単独生成のHTMLで「Related Work」節と3件のSRFIへのリンクを確認。
- 仕様・実装・テスト・バージョン番号は変更していない。
