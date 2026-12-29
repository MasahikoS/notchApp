# Macのポケット（MacNoPocket）

macOS の物理ノッチ（MacBook）およびノッチなし外部ディスプレイのステータスバー中央を活かす、純粋ネイティブ（SwiftUI + AppKit / 外部ライブラリゼロ）の Dynamic Island 型ユーティリティです。  
**macOS 26 Tahoe（Liquid Glass）** に最適化しつつ、**macOS 14 Sonoma / 15 Sequoia** では公開 `NSVisualEffectView` へ自動フォールバックします。

---

## 主な特徴

- **単一パネル・統一サイズ・`MotionTokens` 統一モーション**:
  - オーバーレイ `NSPanel` と背景（Liquid Glass / `NSVisualEffectView`）を単一インスタンスで常時マウント維持し、タブ切替時の再生成やサイズ揺れ・ちらつきを排除しています。
  - パネルフレーム自体は展開最大サイズで固定し、内側 SwiftUI で外枠ガラスと中身の時間差アニメーション（展開: `spring(0.30, 0.86)` → `0.06s` 遅延フェードイン / 収納: `0.08s` フェードアウト → `0.07s` 遅延 `spring(0.22, 0.92)`）を行います。割り込み可能で、`Reduce Motion` 有効時は `0.15s` フェードのみへ切り替わります。
  - 全タブ共通の **Top Safe Inset**（物理ノッチ高さ＋上部余白）と内部 `ScrollView` により、定型文などの縦長コンテンツでもノッチへ食い込みません。
- **閉状態は完全非表示（物理ノッチ画面）**:
  - ノッチ収納時はドット・波形・タイマー等を一切表示せず、周辺メニューバーや作業ウィンドウのクリックを完全に透過します。ノッチ領域へカーソルが触れたときのみ展開します。
  - ノッチのない外部ディスプレイでは、設定で **「極小ハンドル（ステータスバー中央）」** / **「完全非表示」** を選択できます。
- **タブの表示／非表示・並び替えカスタマイズ**:
  - **初期表示（デフォルト 5 タブ）**: `一時置き場` / `音楽` / `PDF 結合` / `画像変換` / `クリップボード履歴`
  - **追加機能（初期非表示・設定画面でいつでも ON/並び替え可）**: `定型文` / `OCR` / `集中（ポモドーロ）` / `カレンダー` / `開発連携（AI / IDE）` / `システム` / `音声・翻訳` / `天気`
  - 選択中タブは単一の `matchedGeometryEffect` ピルが滑らかに横スライドします。
- **徹底した省電力・プライバシー設計**:
  - 起動直後の **外部通信ゼロ**・**権限ダイアログゼロ**（すべて Just-in-Time 個別要求）。
  - 音楽の再生時間補間（`0.5s` `TimelineView`）とライブイコライザは **展開中・再生中・非スクラブ中のみ** 動作し、閉状態・一時停止中は完全停止します。
  - 閉状態・画面スリープ・システムスリープ・画面ロック時はポーリングを完全停止し、XNU カーネルの **Timer Coalescing**・**macOS 低電力モード自動連動**・**App Nap 許可** により待機負荷を最小化します。

---

## 機能一覧

| 初期状態 | タブ名 | 主な機能 |
| :--- | :--- | :--- |
| 表示 | **一時置き場** | 参照専用のファイル一時置き場（削除しても元ファイル不変）、ドラッグ＆ドロップ取り出し、OCR / 画像変換 / PDF 結合への即時送出 |
| 表示 | **音楽** | 公開 AppleEvents による Apple Music / Spotify 制御（`MediaRemote` 非使用）、切れない正方形ジャケット表示、ホバー非依存の再生時間更新、CoreAudio 出力切替・音量調整 |
| 表示 | **PDF 結合** | PDFKit による PDF＋画像のドラッグ順結合（元ファイル不変） |
| 表示 | **画像変換** | ImageIO による PNG / JPEG / HEIC / TIFF 一括変換・長辺リサイズ（元ファイル不変・同名衝突時は `_2` 連番） |
| 表示 | **クリップボード履歴** | オプトイン式（初期 OFF）、macOS 15.4+ `NSPasteboard.AccessBehavior` 準拠、パスワード管理アプリ＆秘匿タイプ自動除外、検索・種別フィルタ・ピン留め・保持上限 |
| 非表示（任意） | **定型文** | 短縮キーワード検索・並び替え・`{{date}}` / `{{date_jp}}` / `{{time}}` / `{{datetime}}` / `{{clipboard}}` 展開（内部スクロール・編集画面もノッチ侵入なし） |
| 非表示（任意） | **OCR** | Vision `VNRecognizeTextRequest` による端末内完結の日英テキスト抽出（画像ファイル / クリップボード / `screencapture -i` 領域選択） |
| 非表示（任意） | **集中（ポモドーロ）** | `Date` 差分計測（スリープ復帰後もズレなし）、作業／短休憩／長休憩、Force Touch ハプティクス＆任意完了音 |
| 非表示（任意） | **カレンダー** | EventKit（Just-in-Time 許可）で直近 36 時間の予定と Zoom / Meet / Teams / Webex / FaceTime 会議リンクを自動抽出・1 クリック参加 |
| 非表示（任意） | **開発連携（AI / IDE）** | イベント駆動 `AF_UNIX` ソケット（`0700` ディレクトリ / `0600` ソケット / 最大 64KB）＋ `status.json` 読み込み（架空のトークン・コスト捏造なし） |
| 非表示（任意） | **システム** | IOKit バッテリー残量＆残り時間、CoreAudio 音声出力切替、HDMI/DisplayPort 音量固定ガード |
| 非表示（任意） | **音声・翻訳** | 端末内完結 `SFSpeechRecognizer`（`requiresOnDeviceRecognition = true`、日英切替）＋ macOS 15+ `TranslationSession` ローカル翻訳 |
| 非表示（任意） | **天気** | 設定またはタブで明示有効化＋地域名指定時のみ Open-Meteo HTTPS API から取得（初期 OFF・30 分キャッシュ・低電力モード 60 分キャッシュ・位置情報権限不要） |

---

## ビルド ＆ パッケージング手順（Command Line Tools 単体）

Xcode 本体は不要で、**Xcode Command Line Tools**（Swift 6.1+ / macOS 14+ SDK）のみでビルドできます。成果物はすべてリポジトリ内の `.build/` および `./build/` に出力されます。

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

### TCC 権限リセットを防ぐ自己署名コード署名手順（推奨）

デフォルトのアドホック署名（`codesign --sign -`）では、再ビルドのたびに `cdhash` が変化し、macOS のプライバシー許可（カレンダー・マイク・音声認識・オートメーション等）がリセットされます。常用する場合はキーチェーンアクセスで自己署名コード署名証明書（例: `MacNoPocket Local Signing`）を作成して以下を実行してください：

```bash
CODESIGN_IDENTITY="MacNoPocket Local Signing" ./scripts/build_app.sh
rm -rf /Applications/MacNoPocket.app
cp -R ./build/MacNoPocket.app /Applications/
open /Applications/MacNoPocket.app
```

---

## キーボードショートカット

- `⌘1`〜`⌘9`: 表示中タブの 1〜9 番目へ切替
- `←` / `→`: 表示中タブを前後に切替（テキスト入力中を除く）
- `Esc`: 展開パネルを閉じる

---

## 公開 API の制約事項

本アプリはプライベート API（`MediaRemote.framework` / `CAFilter` / `CABackdropLayer` 等）を一切使用しないため、以下の制約があります：

- **音楽連携**: Apple Music と Spotify の起動中プロセスのみを AppleEvents 経由で制御します。
- **HDMI / DisplayPort 出力の音量**: `AudioObjectIsPropertySettable == false` の外部モニターは音量変更を無効化し、理由を UI に表示します。
- **Bluetooth 機器（AirPods 等）の詳細バッテリー**: macOS 公開 API からは取得できないため表示しません。
- **macOS 14 でのローカル翻訳**: `Translation` フレームワークは macOS 15 以降のみ対応です。
- **macOS 14–15 の背景質感**: `NSVisualEffectView`（`.hudWindow`）へ自動フォールバックします。

---

## 検証状況（CI 検証済み vs 実機未検証）

### GitHub Actions（`macos-26` + `macos-15`）で検証済み
- Swift 6 リリースビルド（警告 0・エラー 0）、`.app` バンドル生成、`plutil -lint`、`codesign --verify --deep --strict`
- `MacNoPocketCoreCheck`: 全 13 タブの統一固定パネルサイズ、上端中央アンカー、Top Safe Inset、ノッチ一致の閉状態トリガー幅、デフォルト 5 タブと表示／並び替え永続化、最後 1 タブ無効化防止、`visibleTabs` 限定ショートカット
- `MacNoPocketProductivityCheck`: 一時置き場、クリップボード、定型文、Vision OCR、ImageIO 変換、PDFKit 結合
- `MacNoPocketLiveSystemCheck`: ポモドーロ差分計測、会議 URL 抽出、`AF_UNIX` `0700`/`0600` 送受信、メディア補間（再生中前進／一時停止中静止）、IOKit/CoreAudio 安全列挙、天気初期 OFF・通信ゼロ・TTL キャッシュ、低電力モード Coalescing

### 実機 Mac で未検証（ヘッドレス CI 環境の制約による）
- `MotionTokens` 時間差アニメーションの実際の体感・割り込み折り返し、`matchedGeometryEffect` スライドの滑らかさ
- macOS 26 実機 `NSGlassEffectView` の透過・屈折感と視認性
- 物理ノッチ実寸とのフィット、閉状態完全非表示でのホバー進入・離脱ヒステリシス体感、周辺メニューバーのクリック透過
- Force Touch Haptic、Apple Music / Spotify 実アートワーク＆再生制御、EventKit 実カレンダー、実マイク文字起こし＆オフライン翻訳、CoreAudio 実デバイス切替、IOKit 実バッテリー、待機時 CPU 実測
