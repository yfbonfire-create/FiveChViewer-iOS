# 5chビューア（iOS 5ch / pinkチャンネル専用ビューア）

5ch と pinkチャンネル (bbspink) の閲覧専用 iOS アプリです。
Muse スペース版プロトタイプ「5ちゃんねる・pinkちゃんねる専用ビューア」を
通常アプリとして作り直したもので、画面構成・データ形式はプロトタイプに合わせています。
書き込み機能はありません。

- 対応: iOS 17 以上 / SwiftUI / Swift 5 / 外部依存なし (Foundation + SwiftUI のみ)
- 状態: v1。**このコードは作成環境に Xcode / swiftc が無いため未コンパイル検証です。**
  最初のビルドでエラーが出たらログを基に修正してください。制限事項は下記参照。

## 機能

- **板一覧**: 5ch の板メニュー (`menu.5ch.net/bbsmenu.html`、Shift_JIS) を取得して
  カテゴリ別に表示。pink は公式殿堂入り16板を内蔵（pink には機械可読な
  全板カタログが無いため）。板名検索付き。
- **お気に入り板**: 星で登録／解除、編集モードで並び替え。
- **板URL手動追加**: 右上「+」から板URLを貼ると `SETTING.TXT` から板名を読んで
  お気に入り板に追加（pink の殿堂入り以外の板はこれで追加）。
- **お気に入りスレッド**: 板一覧の上部に未読数バッジ付きで表示。
- **スレッド一覧**: `subject.txt` を取得しタイトル＋レス数表示。星でお気に入り、
  引っ張って更新、スレ名検索、既読スレには未読数バッジ。
- **スレッド表示**: dat を取得してレス表示（名前・日付・ID・本文）。
  `>>N` アンカーはタップでポップアップ表示、URL はブラウザで開く。
  既読位置を保存し、次回は未読の先頭から表示。「未読の先頭へ」「スレの最後へ」
  ジャンプボタン付き。末尾まで読むと未読数は0になる。
  レス長押しで「このID／名前をNGに追加」。
- **NGルール**: NGワード／NG ID／NG名前。設定で「完全に隠す」か
  「折りたたんでタップ表示」か切り替え可能。
- **履歴**: 開いたスレッドを新しい順に最大200件、未読数バッジと星付き。
  スワイプ削除・全削除。
- **設定**: 本文の文字サイズ (11〜24)、NG表示方法、NGルール管理、
  JSON エクスポート／インポート。
- **ホームボタン**: スレッド一覧・スレッド画面の家アイコンで板一覧へ一気に戻る。

## 構成

```
FiveChViewer.xcodeproj        Xcode プロジェクト（そのまま開ける）
project.yml                   XcodeGen 用定義（pbxproj 再生成時の予備。通常は不要）
FiveChViewer/
  FiveChViewerApp.swift       @main エントリ
  Models/
    Models.swift              板・スレッド・レス・NGルール・ユーザーデータのモデル
  Services/
    BBSClient.swift           板メニュー / subject.txt / dat / SETTING.TXT 取得
                              （専用ブラウザ形式UA、pink殿堂入り板リスト内蔵）
    Parsers.swift             Shift_JIS (Windows-31J) デコードと各形式の解析
    UserDataStore.swift       お気に入り・履歴・既読位置・NG・設定の保存
                              （Application Support に JSON。形式はエクスポートと同一）
  Views/
    ContentView.swift         タブ構成（板一覧 / 履歴 / 設定）と遷移定義
    BoardListView.swift       板一覧・お気に入り・板URL追加・板名検索
    ThreadListView.swift      スレッド一覧
    ThreadView.swift          スレッド表示・アンカー・ジャンプ・NG表示
    HistoryView.swift         履歴
    SettingsView.swift        文字サイズ・NGルール・JSON入出力
  Info.plist                  表示名「5chビューア」など
  Assets.xcassets             AppIcon（枠のみ、画像は未設定）/ AccentColor
.github/workflows/build.yml   GitHub Actions（手動実行とタグ時のみ。分数節約）
```

## Xcode での開き方・ビルド

1. `FiveChViewer.xcodeproj` を Xcode 15 以降で開く。
2. ターゲット「FiveChViewer」の Signing & Capabilities で自分の Team を選ぶ。
   Bundle Identifier は初期値 `com.example.fivechviewer` なので、
   実機で使う場合は自分のものに変更する。
3. 実機またはシミュレータを選んで Run。

XcodeGen を使う場合は `brew install xcodegen` のあと `xcodegen generate` で
`project.yml` から再生成できます（同梱 pbxproj と二重管理になるため通常は不要）。

## GitHub Actions

`.github/workflows/build.yml` は **手動実行 (workflow_dispatch) と `v*` タグ push のみ**
で動きます（Actions 無料分数の節約のため、通常 push では実行しません）。
内容は iOS シミュレータ向けの署名なしビルドで、コンパイルが通るかの確認用です。
実機配布（TestFlight 等）は Xcode から行ってください。

## データ形式 (JSON エクスポート／インポート)

Muse スペース版プロトタイプのエクスポート形式 `muse-5ch-viewer/1` と
フィールドを一致させてあります。プロトタイプでエクスポートした JSON を
そのままインポートでき、このアプリのエクスポートもプロトタイプ側へ戻せます
（NGルールの `id` は任意項目として読みます）。

```json
{
  "format": "muse-5ch-viewer/1",
  "exportedAt": "2026-12-13T07:00:03.405Z",
  "favorites": [
    { "site": "pink", "server": "mercury.bbspink.com", "dir": "avideo", "name": "AV総合" }
  ],
  "threadFavorites": [
    { "site": "5ch", "server": "egg.5ch.io", "dir": "android", "boardName": "Android",
      "threadKey": "1786500971", "title": "…", "lastResCount": 503,
      "createdAt": "2026-11-10T09:49:26.736Z" }
  ],
  "history": [
    { "site": "pink", "server": "mercury.bbspink.com", "dir": "avideo", "boardName": "AV総合",
      "threadKey": "1793021178", "title": "…", "lastResCount": 164,
      "viewedAt": "2026-12-13T06:33:06.007Z" }
  ],
  "readPositions": [
    { "site": "pink", "server": "mercury.bbspink.com", "dir": "avideo",
      "threadKey": "1769951735", "lastReadRes": 135, "totalRes": 904 }
  ],
  "ngRules": [
    { "id": "…", "kind": "word", "pattern": "NGワード" }
  ],
  "settings": { "fontSize": 15, "hideNg": true }
}
```

- `site` は `"5ch"` か `"pink"`、`server` はホスト名そのもの
  （例 `egg.5ch.io`, `mercury.bbspink.com`）。
- NGルールの `kind` は `"word"` / `"id"` / `"name"`。
- インポートは現在のデータをすべて置き換えます。
- 未読数は「最後に確認したレス数 (lastResCount) − 既読位置 (lastReadRes)」で
  計算します。スレッドを開くたびに lastResCount が更新されます。

## 通信仕様メモ

- 板メニュー: `https://menu.5ch.net/bbsmenu.html`（失敗時は `menu.5ch.io`）
- スレッド一覧: `https://{server}/{dir}/subject.txt`
- スレッド本文: `https://{server}/{dir}/dat/{threadKey}.dat`
- 板名解決: `https://{server}/{dir}/SETTING.TXT` の `BBS_TITLE`
- すべて Shift_JIS (Windows-31J) としてデコード。
  User-Agent は専用ブラウザ形式 `Monazilla/1.00 (FiveChViewer/1.0)`。

## 制限事項・既知の問題

- **未コンパイル検証**（作成環境に Xcode が無いため）。構文・構造の目視確認のみ。
- dat は毎回全文取得（差分取得なし）。1000レス級でも通常は問題ない想定。
- pink は殿堂入り16板のみ内蔵。それ以外は板URL手動追加で対応。
- お気に入りスレッド／履歴の未読数は、スレッドを開いた時点のレス数が基準。
  開いていない間の新着は反映されない。
- AppIcon は枠のみで画像未設定（警告が出る場合あり）。
- 画像のインライン表示・ID抽出・レス検索などは未実装。
