# Macのポケット（MacNoPocket）

macOS 14 Sonoma 以上（macOS 26 Tahoe のネイティブ Liquid Glass 最適化）向けの、純粋ネイティブ SwiftUI + AppKit パーソナル Dynamic Island / ノッチ拡張ユーティリティです。

> 本実装は `Mac_no_Pocket_Dynamic_Island_Spec.md` のみを唯一の正として、既存ソースを一切参照せずゼロからクリーン構築しています。

## 現在の進捗（段階 2: Productivity 実装済み）

| 段階 | 内容 | 状態 |
| :--- | :--- | :--- |
| **段階 1** | Core（ノッチ幾何・浮遊ピル・Liquid Glass 背景・開閉アニメーション・Haptic・設定ウインドウ）＋空のタブシェル | **実装済み** |
| **段階 2** | Productivity（Shelf・クリップボード履歴・定型文・OCR・画像形式変換・PDF 結合） | **実装済み** |
| 段階 3 | Live & System（音楽・ポモドーロ・カレンダー・開発ステータス Unix Socket/JSON・システム状態・音声） | 未実装（次段階） |
| 段階 4 | 天気（初期 OFF）および詳細設定・統合仕上げ | 未実装 |

## 実装済みモジュール

### Core（`MacNoPocketCore`）
- **非不透明 Liquid Glass**:
  - **macOS 26+（Tahoe）**: 透明ボーダーレス `NSPanel` の背後に AppKit **`NSGlassEffectView`** を配置し、背後の作業ウィンドウや壁紙が実際に透過・屈折する構成（上段タブバーには `GlassEffectContainer` + `.glassEffect(...)` を統合）。
  - **macOS 14–15**: **`NSVisualEffectView`**（`.behindWindow` / `.hudWindow` / `.active`）＋ダークスモークティント（デフォルト `56%`、スライダー範囲 `25–75%`）＋リムハイライトでフォールバック。
  - **アクセシビリティ**: Reduce Transparency / Increase Contrast / Reduce Motion を `NSWorkspace.shared.notificationCenter` 経由で即時反映。
- **ノッチ幾何・浮遊ピル**: `auxiliaryTopLeftArea` / `auxiliaryTopRightArea` を `screen.frame.minX` 差分で計算。ノッチなし・外部ディスプレイ・クラムシェル移行時はメニューバー下 `8pt` の浮遊ピルへ自動切替。
- **Haptic / 省電力 / 誤クローズ防止**: `250ms` クールダウン付き Haptic、閉状態アニメーションループなし、ピン留め・テキスト入力・メニュー/ポップオーバー・ドラッグ中の自動縮小抑止。

### Productivity（`MacNoPocketProductivity`）
- **ファイル一時置き場（Shelf）**: 複数ファイルドロップ／追加、参照登録のみ（元ファイルを絶対に移動・削除しない）、`QLThumbnailGenerator` サムネイル、Quick Look プレビュー、Finder 表示、ドラッグ取り出し、OCR / 画像変換 / PDF 結合へのクイック送信。
- **クリップボード履歴（初期 OFF・オプトイン）**: 起動時は読み取り・ポーリングともにゼロ。macOS 15.4+ の `NSPasteboard.AccessBehavior` を尊重し、`.alwaysDeny` 時は停止・設定誘導、`.ask` 時は自動ポーリングを停止して手動取得ボタンへ切替。パスワードマネージャー（1Password / Keychain / Passwords / Bitwarden / KeePassXC 等）および `ConcealedType` / `TransientType` を自動除外。保持件数・保持期間設定、ピン留め保護付き。
- **定型文（スニペット）**: ローカル JSON（`0700` ディレクトリ）で追加・編集・削除・上下並替・検索・カテゴリ絞込・ワンクリックコピー。`{{date}}` / `{{date_jp}}` / `{{time}}` / `{{datetime}}` / `{{clipboard}}` 展開に対応。
- **OCR（文字認識）**: Apple Vision（`VNRecognizeTextRequest`、日本語 `ja-JP` / 英語 `en-US`）で端末内完結処理（外部送信なし）。画像ドロップ・選択・クリップボード画像・明示操作時のみの画面領域キャプチャ（`/usr/sbin/screencapture -i -x`）に対応し、結果編集・コピー・定型文保存が可能。
- **画像形式変換**: ImageIO 公開 API で PNG / JPEG / HEIC / TIFF 変換（品質スライダー・任意リサイズ）。元ファイルは上書きせず `_converted` / `_converted_2` 等の別名保存。**WebP 書き出し可否は実行時に `CGImageDestinationCopyTypeIdentifiers()` で判定し、非対応環境では非活性表示します**。
- **PDF 結合**: PDFKit で複数 PDF・画像をドラッグ並替し、ページ数を確認して単一 PDF に新規書き出し（元ファイル不変）。

## ビルド手順（Command Line Tools 単体）

`~/Downloads` と完全に分離された `./.build/` および `./build/MacNoPocket.app` に出力されます。

```bash
# リリースビルド
swift build -c release

# XCTest 不要の自己検証
swift run -c release MacNoPocketCoreCheck
swift run -c release MacNoPocketProductivityCheck

# .app バンドル生成（./build/MacNoPocket.app）
chmod +x scripts/build_app.sh
./scripts/build_app.sh
```

起動:

```bash
open build/MacNoPocket.app
```

## 自己署名証明書によるコード署名（TCC リセット防止）

アドホック署名（`codesign --sign -`）ではリビルドごとに `cdhash` が変わり TCC 許可（画面収録・カレンダー・マイク・オートメーション等）がリセットされます。キーチェーンアクセスで自己署名ルート証明書（種類: `コード署名`）を一度作成し、以下のように指定してください。

```bash
CODESIGN_IDENTITY="MacNoPocket Local Dev" ./scripts/build_app.sh
```

※ Gatekeeper / SIP の変更・無効化は行いません。

## 公開 API 制約メモ

- プライベート `MediaRemote.framework` は使用しません（段階 3 の音楽制御は公開 API のみで実装予定）。
- 標準 macOS ImageIO の公開 API では WebP の書き出しに対応していない環境があり、UI 上で自動検出して非対応表示を行います。
- 取得できない AI 使用量（トークン数・料金・残量等）は推測・捏造せず、「—」または非表示とします。

## 検証状況（段階 2 時点）

### 検証済み（GitHub Actions macOS ランナー）
- `macos-26`（Tahoe SDK）および `macos-15`（Xcode 16.4 / SDK 15.5）での `swift build -c release`、`./scripts/build_app.sh`（`plutil -lint` / `codesign --verify`）
- `MacNoPocketCoreCheck`（ノッチ座標・負 X 座標・浮遊ピル 8pt・Haptic デバウンス・自動縮小ガード・同心角丸・スモーク透明度・シルエット `hitTest`）
- `MacNoPocketProductivityCheck`（`0700` ディレクトリ権限、Shelf 元ファイル不変、Clipboard オプトイン・除外アプリ・秘匿タイプ・保持期限/件数剪定、Snippet CRUD/並替/プレースホルダー展開、実 Vision OCR 認識、実 ImageIO JPEG/TIFF/HEIC 変換・リサイズ・`_2` 別名保存・元ファイル不変、実 PDFKit PDF+画像 3 ページ結合・元ファイル不変）
- `MacNoPocketPreviewRenderer`（段階 1 ビューの macOS 26 `@2x` オフスクリーン PNG 描画）

### 実機未検証（理由付き）
リモート Linux VM およびヘッドレス CI ランナーには物理 MacBook ディスプレイ・Force Touch トラックパッド・GUI デスクトップセッションが存在しないため、以下は **未検証** です。

- 実ウィンドウ・壁紙背後の `NSGlassEffectView` / `NSVisualEffectView` 実際の透過・屈折感と文字コントラスト（4.5:1 以上）
- 物理ノッチ位置合わせ・マルチディスプレイ着脱・クラムシェル・フルスクリーン Space 挙動
- Force Touch トラックパッドの実 Haptic 振動感と閉状態アイドル CPU（目標 0–1%）
- Finder からの実ファイルドラッグ＆ドロップ、別アプリへのドラッグ取り出し、Quick Look 実パネル挙動
- macOS 15.4+ 実機での `NSPasteboard.AccessBehavior` 許可／確認／拒否アラート挙動
- 画面領域キャプチャ（`screencapture -i`）の実 TCC 権限ダイアログと許可・拒否時 UX
- VoiceOver / Reduce Transparency / Increase Contrast / Reduce Motion の実機操作感
