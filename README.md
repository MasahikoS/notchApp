# Macのポケット（MacNoPocket）

macOS 14 Sonoma 以上（macOS 26 Tahoe のネイティブ Liquid Glass 最適化）向けの、純粋ネイティブ SwiftUI + AppKit パーソナル Dynamic Island / ノッチ拡張ユーティリティです。

> 本実装は `Mac_no_Pocket_Dynamic_Island_Spec.md` のみを唯一の正として、既存ソースを一切参照せずゼロからクリーン構築しています。

## 現在の進捗（段階 1: Core & 空のタブシェル）

| 段階 | 内容 | 状態 |
| :--- | :--- | :--- |
| **段階 1** | Core（ノッチ幾何・浮遊ピル・Liquid Glass 背景・開閉アニメーション・Haptic・設定ウインドウ）＋空のタブシェル | **実装済み** |
| 段階 2 | Productivity（Shelf・クリップボード履歴・定型文・OCR・画像形式変換・PDF 結合） | 未実装（次段階） |
| 段階 3 | Live & System（音楽・ポモドーロ・カレンダー・開発ステータス Unix Socket/JSON・システム状態・音声） | 未実装 |
| 段階 4 | 天気（初期 OFF）および詳細設定・統合仕上げ | 未実装 |

## 設計方針・主な技術ポイント

- **非不透明 Liquid Glass（真っ黒な塗りつぶし不採用）**
  - **macOS 26+（Tahoe）**: 透明ボーダーレス `NSPanel` の背後に AppKit **`NSGlassEffectView`** を配置し、背後の作業ウィンドウや壁紙が実際に透過・屈折する構成（上段タブバーには `GlassEffectContainer` + `.glassEffect(...)` を統合し、内側カードには非ガラスの控えめな半透明トーンを用いてガラス多重重ねを回避）。
  - **macOS 14–15**: **`NSVisualEffectView`**（`blendingMode = .behindWindow` / `material = .hudWindow` / `state = .active`）＋暗色スモークティント＋繊細なリムハイライトでフォールバック。
  - **アクセシビリティ**: システムの「透明度を下げる（`accessibilityReduceTransparency`）」が ON の場合のみ不透明チャコールへ切替。「コントラストを上げる」「視差効果を減らす」も `NSWorkspace.shared.notificationCenter` 経由で即時反映。
- **ノッチ幾何・マルチディスプレイ・クラムシェル対応**
  - `NSScreen.auxiliaryTopLeftArea` / `auxiliaryTopRightArea` のグローバル座標（左下原点）から `screen.frame.minX` 差分で物理ノッチ領域を算出。
  - 物理ノッチがない画面（外部ディスプレイやクラムシェル時）では自動的にメニューバー下 **8pt** の浮遊ピル型へ切替。
  - `NSApplication.didChangeScreenParametersNotification` / `screensDidWakeNotification` / `activeSpaceDidChangeNotification` に追従。
- **省電力・ゼロ通信起動・誤クローズ防止**
  - 閉状態は静止描画（波形アニメーションループ・常駐タイマーなし）。
  - ホバー進入遅延（デフォルト `0.12s`）および離脱ヒステリシス（`0.30s`）はワンショット・キャンセル可能な `Task` で制御。
  - 起動直後の外部通信および権限ダイアログはゼロ。
  - ピン留め中・テキスト入力中・メニュー/ポップオーバー表示中・ファイルドラッグ中は自動縮小を抑止。
- **Haptic Feedback**
  - `NSHapticFeedbackManager.defaultPerformer` を使用（`.generic` / `.alignment` / `.levelChange`）。
  - **250ms クールダウン（デバウンス）** を必須とし、設定ウインドウから OFF 可能。
- **独立設定ウインドウ**
  - 通常 `NSWindow`（`.fullScreenAuxiliary` を付けないためフルスクリーン Space 上へ重ならない）として分離。

## ビルド手順（Command Line Tools 単体）

Xcode 本体は不要です。`~/Downloads` とは完全に分離された `./.build/` および `./build/MacNoPocket.app` に出力されます。

```bash
# リリースビルド
swift build -c release

# XCTest 不要の Core ロジック自己検証
swift run -c release MacNoPocketCoreCheck

# .app バンドル生成（./build/MacNoPocket.app）
chmod +x scripts/build_app.sh
./scripts/build_app.sh
```

起動:

```bash
open build/MacNoPocket.app
```

## 自己署名証明書によるコード署名（TCC リセット防止）

`codesign --sign -`（アドホック署名）では、リビルドごとに `cdhash` が変化し、今後の段階で付与する TCC 権限（カレンダー・マイク・音声認識・オートメーション等）がリセットされます。ローカル開発時は「キーチェーンアクセス」で自己署名コード署名証明書を一度だけ作成し、以下のように指定することを推奨します。

1. 「キーチェーンアクセス」を開く
2. メニュー `キーチェーンアクセス` → `証明書アシスタント` → `証明書を作成…`
3. 名前: 例 `MacNoPocket Local Dev`
4. 固有名の種類: `自己署名ルート`、証明書の種類: **`コード署名`** を選択して作成
5. 作成した証明書を使ってビルド・署名:

```bash
CODESIGN_IDENTITY="MacNoPocket Local Dev" ./scripts/build_app.sh
```

※ Gatekeeper / SIP の変更・無効化は行いません。

## 公開 API 制約（仕様遵守メモ）

- プライベート `MediaRemote.framework` は使用しません（段階 3 の音楽制御は公開 API / AppleScript・JXA・ScriptingBridge のみで実装予定）。
- 取得できない AI 使用量（トークン数・料金・残量等）は推測・捏造せず、「—」または非表示とします。
- ファイル一時置き場はドラッグ元を移動・削除せず、常に `.copy` / 参照として扱います。

## 検証状況（段階 1）

### 検証済み（GitHub Actions macOS ランナー）
- `macos-26` ランナー（Tahoe SDK）での `swift build -c release`、`MacNoPocketCoreCheck`、`./scripts/build_app.sh`、`plutil -lint`、`codesign --verify --deep --strict`
- `macos-15` ランナー（macOS 15 フォールバック SDK）での同上ビルド・自己検証・バンドル検証
- `MacNoPocketCoreCheck` による単体ロジック確認:
  - 物理ノッチあり（原点 `x=0` および負のグローバル X 座標 `x=-1512`）の座標計算
  - ノッチなし外部ディスプレイの浮遊ピル自動切替とメニューバー下 `8pt` オフセット
  - `HapticsService` の 250ms クールダウン抑制・復帰・OFF 設定
  - `PocketShellState.shouldPreventAutoCollapse` の 4 条件
  - 同心角丸計算（`outer - inset` および最小値クランプ）
  - 非不透明スモークティントおよびシルエット `hitTest` パス包含/除外判定

### 実機未検証（理由付き）
リモート開発環境およびヘッドレス CI ランナーには物理 MacBook Pro ディスプレイ・Force Touch トラックパッド・GUI デスクトップセッションが存在しないため、以下は実機での確認が未実施です。

- Liquid Glass（`NSGlassEffectView` / `NSVisualEffectView`）の実背景ウィンドウ（白系ブラウザ・黒系エディタ・派手な壁紙）に対する実際の透過・屈折感と文字コントラスト（4.5:1 以上）
- 物理ノッチ周辺の実機ピクセル位置合わせ（凹みカーブ・Retina スケール変更時）
- ノッチあり MacBook と外部ディスプレイ間の着脱・クラムシェル移行・フルスクリーン Space 遷移時の実挙動
- Force Touch トラックパッドでの実 Haptic 振動感とデバウンス体感
- 閉状態のアイドル CPU 使用率（Activity Monitor / Instruments 計測、目標 0–1%）
- VoiceOver 読み上げ順・Reduce Transparency / Increase Contrast / Reduce Motion の実機外観切替
- 実マウスでのホバー展開遅延・離脱ヒステリシス・ピン留め・`Esc`/外側クリック操作感
- 実機スクリーンショット（現状の参考画像は仕様書添付の **設計プレビュー** のみ）
