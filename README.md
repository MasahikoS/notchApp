# Macのポケット（MacNoPocket）

macOS の物理ノッチ（MacBook）およびノッチなし外部ディスプレイのステータスバー中央を活かす、純粋ネイティブ（SwiftUI + AppKit / 外部ライブラリゼロ）の Dynamic Island 型ユーティリティです。  
**macOS 14 Sonoma / 15 Sequoia / 26 Tahoe** に対応し、Command Line Tools 単体でビルドできます。

---

## 主な特徴

- **物理ノッチ一体型ブラック外枠 & Dynamic Island 風モーフィング**:
  - 外枠は物理ノッチ・黒メニューバーに完全に溶け込む **不透明ブラック（`Color.black`）** に統一し、上端左右の凹みカーブ（concave ear / fillet）と上辺を透過させた控えめなリムによって「物理ノッチそのものが下へ広がっている」一体感を演出します。
  - `scaleEffect` ではなく **`OverlaySilhouetteShape`（`Animatable`）の `width`・`height`・`shoulderRadius`・`bottomCornerRadius` を直接補間** し、物理ノッチ寸法（`notchWidth × notchHeight`）から目標サイズへ展開します。
  - スプリング数値（[`MotionTokens.swift`](Sources/MacNoPocketCore/Design/MotionTokens.swift) に一元化）:
    - 展開: `.spring(response: 0.36, dampingFraction: 0.78)`（`0.06s` 遅延で中身が `opacity 0→1` / `scale 0.94→1.0` / `blur 5→0` / `offset y:-6→0`）
    - 収納: 中身を `0.09s` `easeOut` で `opacity 1→0` / `blur 0→4` へ溶かした直後、`0.08s` 遅延で `.spring(response: 0.24, dampingFraction: 0.90)` で物理ノッチへ収束
    - 割り込み可能で、`accessibilityReduceMotion` 有効時は `blur`・`scale`・スプリングを無効化し `0.15s` フェードのみへ切り替えます。
  - 固定フレームの `NSPanel` には左右・下側のみ透明なオーバーシュート余白（`12pt`）を確保し、展開スプリングがウィンドウ端でクリップされないようにしています（`panel.setFrame` は初期表示と画面構成変更時のみ）。
- **厳密なグローバル座標ホバー判定 & 閉状態完全非表示**:
  - 閉状態は **`panel.ignoresMouseEvents = true`** によりメニューバー操作と完全に干渉せず、物理ノッチあり画面では UI 要素ゼロの完全非表示です。
  - ホバー判定は `NSEvent.mouseLocation`・`screen.frame`・`auxiliaryTopLeftArea`・`auxiliaryTopRightArea` をすべて **グローバル左下原点** で統一計算し、**物理ノッチ実寸矩形 ±1pt** に厳密制限したうえで、誤進入防止の進入判定時間（既定 **`0.08s`**、`0.04〜0.30s` で設定可）を設けています。
  - ノッチのない外部ディスプレイでは、設定で **「極小ハンドル（ステータスバー中央）」** / **「完全非表示」** を選択できます。
- **全タブ共通 `36pt` 固定ツールバーテンプレート & Top Safe Inset**:
  - 共通の [`PocketModulePageTemplate`](Sources/MacNoPocketCore/Shell/PocketModulePageTemplate.swift) と [`PocketToolbarButtonStyle`](Sources/MacNoPocketCore/Design/DesignTokens.swift)（高さ `26pt`）により、ピッカーやスライダーの有無に関わらず全タブのツールバー高さ・左端ボタン座標・空状態の垂直アンカーを完全統一しています。
  - 全タブ共通の **Top Safe Inset** と内部 `ScrollView` により、定型文などの縦長コンテンツでもノッチへ食い込みません。
- **タブの表示／非表示・並び替えカスタマイズ**:
  - **初期表示（デフォルト 5 タブ）**: `一時置き場` / `音楽` / `PDF 結合` / `画像変換` / `クリップボード履歴`
  - **追加機能（初期非表示・設定画面でいつでも ON/並び替え可）**: `定型文` / `OCR` / `集中（ポモドーロ）` / `カレンダー` / `開発連携（AI / IDE）` / `システム` / `音声・翻訳` / `天気`
  - 選択中タブは単一の `matchedGeometryEffect` ピルが滑らかに横スライドします。
- **徹底した省電力・プライバシー設計**:
  - 起動直後の **外部通信ゼロ**・**権限ダイアログゼロ**（すべて Just-in-Time 個別要求）。
  - 音楽の再生時間補間（`0.5s` `TimelineView`）とライブイコライザは **展開中・再生中・非スクラブ中のみ** 動作し、閉状態・一時停止中は完全停止します。
  - 閉状態・画面スリープ・システムスリープ・画面ロック時はポインター監視／ポーリングを停止し、**Timer Coalescing**・**macOS 低電力モード自動連動**・**App Nap 許可** により待機負荷を最小化します。

---

## 機能一覧

| 初期状態 | タブ名 | 主な機能 |
| :--- | :--- | :--- |
| 表示 | **一時置き場** | 参照専用（元ファイル不変）、ツールバー右側の **一覧表示（`list.bullet`）／サムネイルグリッド表示（`square.grid.2x2`）** 切替（`UserDefaults` 永続化）、Quick Look、他アプリへのドラッグ取り出し、OCR / 画像変換 / PDF 結合への送出 |
| 表示 | **音楽** | 公開 AppleEvents による Apple Music / Spotify 制御（`MediaRemote` 非使用）、切れない正方形ジャケット表示、ホバー非依存の再生時間更新、CoreAudio 出力切替・音量調整 |
| 表示 | **PDF 結合** | PDFKit による PDF＋画像のドラッグ順結合（元ファイル不変） |
| 表示 | **画像変換** | ImageIO による PNG / JPEG / HEIC / TIFF 一括変換・長辺リサイズ（元ファイル不変・同名衝突時は `_2` 連番） |
| 表示 | **クリップボード履歴** | オプトイン式（初期 OFF）、macOS 15.4+ `NSPasteboard.AccessBehavior` 準拠、パスワード管理アプリ＆秘匿タイプ自動除外、検索・種別フィルタ・ピン留め・保持上限 |
| 非表示（任意） | **定型文** | 短縮キーワード検索・並び替え・`{{date}}` / `{{date_jp}}` / `{{time}}` / `{{datetime}}` / `{{clipboard}}` 展開 |
| 非表示（任意） | **OCR** | Vision `VNRecognizeTextRequest` による端末内完結の日英テキスト抽出 |
| 非表示（任意） | **集中（ポモドーロ）** | `Date` 差分計測（スリープ復帰後もズレなし）、作業／短休憩／長休憩、Force Touch ハプティクス＆任意完了音 |
| 非表示（任意） | **カレンダー** | EventKit（Just-in-Time 許可）で直近 36 時間の予定と Zoom / Meet / Teams / Webex / FaceTime 会議リンクを自動抽出・1 クリック参加 |
| 非表示（任意） | **開発連携（AI / IDE）** | イベント駆動 `AF_UNIX` ソケット（`0700` ディレクトリ / `0600` ソケット / 最大 64KB）＋ `status.json` 読み込み |
| 非表示（任意） | **システム** | IOKit バッテリー残量＆残り時間、CoreAudio 音声出力切替、HDMI/DisplayPort 音量固定ガード |
| 非表示（任意） | **音声・翻訳** | 端末内完結 `SFSpeechRecognizer`（`requiresOnDeviceRecognition = true`、日英切替）＋ macOS 15+ `TranslationSession` ローカル翻訳 |
| 非表示（任意） | **天気** | 設定またはタブで明示有効化＋地域名指定時のみ Open-Meteo HTTPS API から取得（初期 OFF・30 分キャッシュ・低電力モード 60 分キャッシュ・位置情報権限不要） |

---

## ビルド ＆ パッケージング手順（Command Line Tools 単体）

Xcode 本体は不要で、**Xcode Command Line Tools**（Swift 6.1+ / macOS 14+ SDK）のみでビルドできます。

```bash
# 1. リリースビルド & セルフチェック実行
swift build -c release
swift run -c release MacNoPocketCoreCheck
swift run -c release MacNoPocketProductivityCheck
swift run -c release MacNoPocketLiveSystemCheck

# 2. .app バンドル生成（./build/MacNoPocket.app）
./scripts/build_app.sh

# 3. 起動
open ./build/MacNoPocket.app
```

---

## キーボードショートカット

- `⌘1`〜`⌘9`: 表示中タブの 1〜9 番目へ切替
- `←` / `→`: 表示中タブを前後に切替（テキスト入力中を除く）
- `Esc`: 展開パネルを閉じる

---

## 検証状況（CI 検証済み vs 実機未検証）

### GitHub Actions（`macos-26` + `macos-15`）で検証済み
- Swift 6 リリースビルド（警告 0・エラー 0）、`.app` バンドル生成、`plutil -lint`、`codesign --verify --deep --strict`
- `MacNoPocketCoreCheck`: 物理ノッチ高さ上限、グローバル左下原点での `collapsedGlobalHitRect`（正／負 X 座標・ノッチ外 3pt 除外）、オーバーシュート余白込み固定フレーム、全 13 タブ同一サイズ、進入判定 `0.08s`、統一 `36pt` ツールバー、純黒サーフェス、`OverlaySilhouetteShape.animatableData`
- `MacNoPocketProductivityCheck`: 一時置き場（元ファイル保護＋`viewMode` リスト／グリッド永続化）、クリップボード、定型文、Vision OCR、ImageIO 変換、PDFKit 結合
- `MacNoPocketLiveSystemCheck`: ポモドーロ差分計測、会議 URL 抽出、`AF_UNIX` `0700`/`0600` 送受信、メディア補間、IOKit/CoreAudio 安全列挙、天気初期 OFF・キャッシュ、低電力モード Coalescing

### 実機 Mac で未検証（ヘッドレス CI 環境の制約による）
- Dynamic Island モーフィング（`0.36/0.78` 展開・`0.24/0.90` 収納・`opacity`+`scale`+`blur` 時間差・閉じかけ即時折り返し）の実際の体感と描画負荷
- 実機物理ノッチ・黒メニューバーとの色味・凹みカーブ（ear）の一致度、マルチディスプレイ時の `NSEvent.mouseLocation` ホバー精度および `ignoresMouseEvents` 透過感
- 一時置き場グリッドモードでの実ファイル `QLThumbnailGenerator` サムネイル描画・Quick Look・他アプリへのドラッグ取り出し体感
- Force Touch Haptic、Apple Music / Spotify 実アートワーク＆再生制御、EventKit 実カレンダー、実マイク文字起こし＆オフライン翻訳、CoreAudio 実デバイス切替、IOKit 実バッテリー、待機時 CPU 実測
