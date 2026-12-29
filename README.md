# Macのポケット（MacNoPocket）

macOS の物理ノッチ（MacBook）およびノッチなし外部ディスプレイのステータスバー中央を活かす、純粋ネイティブ（SwiftUI + AppKit / 外部ライブラリゼロ）の Dynamic Island 型ユーティリティです。  
**macOS 26 Tahoe（Liquid Glass）** に最適化しつつ、**macOS 14 Sonoma / 15 Sequoia** では公開 `NSVisualEffectView` へ自動フォールバックします。

---

## 主な特徴

- **Liquid Glass & 非黒ベタ設計**: 真っ黒（`#000000`）な不透明塗りつぶしを使わず、背後の作業ウィンドウがわずかに透過・屈折する暗色スモーク付きガラス表現（`accessibilityReduceTransparency` ON 時のみ不透明チャコールへ自動切替）。
- **ステータスバー完全格納（閉状態）**: 折りたたみ中はノッチあり／ノッチなし両画面とも OS ステータスバーの高さ内に収まり、作業ウィンドウ側へ一切はみ出しません。
- **タブ連動のコンパクト Dynamic Island 挙動**: ノッチ左右のウィングに 5 タブ・ピン留め・設定を統合し、タブごとに最適なパネルサイズへ自動リサイズ。
- **徹底した省電力・プライバシー設計**:
  - 起動直後の **外部通信ゼロ**・**権限ダイアログゼロ**（すべて Just-in-Time 個別要求）。
  - 閉状態・画面スリープ・システムスリープ・画面ロック時はポーリングと描画ループを完全停止。
  - XNU カーネルの **Timer Coalescing**（`Task.sleep(for:tolerance:)`）・**macOS 低電力モード自動連動**・**表示中タブ限定ポーリング**・**App Nap 許可** により、待機時バッテリー消費を最小限に抑えます。

---

## 機能一覧

| タブ | モジュール | 主な機能 |
| :--- | :--- | :--- |
| **1. ポケット** | 一時置き場（Shelf） | 参照専用のファイル一時置き場（削除しても元ファイル不変）、ドラッグ＆ドロップ取り出し、OCR / 画像変換 / PDF 結合への即時送出 |
| | ミニ音楽カード | アルバム色アンビエントグロー付きミニプレイヤー（再生/一時停止・前後曲・進捗バー） |
| | 集中 / AI バッジ | ポモドーロ残り時間・1 タップ開始/一時停止・ローカル AI/IDE 稼働バッジ |
| **2. ツール** | クリップボード履歴 | オプトイン式（初期 OFF）、macOS 15.4+ `NSPasteboard.AccessBehavior` 準拠、パスワード管理アプリ＆秘匿タイプ自動除外、検索・種別フィルタ・ピン留め・保持上限 |
| | 定型文（Snippets） | 短縮キーワード検索・並び替え・`{{date}}` / `{{date_jp}}` / `{{time}}` / `{{datetime}}` / `{{clipboard}}` 展開 |
| | 画面 OCR | Vision `VNRecognizeTextRequest` による端末内完結の日英テキスト抽出（画像ファイル / クリップボード / `screencapture -i` 領域選択） |
| | 画像形式変換 | ImageIO による PNG / JPEG / HEIC / TIFF 一括変換・長辺リサイズ（元ファイル不変・同名衝突時は `_2` 連番） |
| | PDF 結合 | PDFKit による PDF＋画像のドラッグ順結合（元ファイル不変） |
| **3. 音楽** | 強化版メディアプレイヤー | 公開 AppleEvents による Apple Music / Spotify 制御（`MediaRemote` 非使用）、アルバム色アンビエントグロー、レコード盤演出、低負荷ライブイコライザ、発光スクラバー、CoreAudio 出力切替・音量調整 |
| **4. 集中** | ポモドーロタイマー | `Date` 差分計測（スリープ復帰後もズレなし）、作業／短休憩／長休憩、Force Touch ハプティクス＆任意完了音、閉状態 2pt 進捗バー |
| | カレンダー | EventKit（Just-in-Time 許可）で直近 36 時間の予定と Zoom / Meet / Teams / Webex / FaceTime 会議リンクを自動抽出・1 クリック参加 |
| | 天気（任意・初期 OFF） | 設定で明示有効化＋地域名指定時のみ Open-Meteo HTTPS API から取得（30 分キャッシュ・低電力モード 60 分キャッシュ・位置情報権限不要） |
| **5. 開発** | AI / IDE ステータス | イベント駆動 `AF_UNIX` ソケット（`0700` ディレクトリ / `0600` ソケット / 最大 64KB）＋ `status.json` 読み込み。受信した項目のみを表示（架空のトークン・コスト捏造なし） |
| | システム | IOKit バッテリー残量＆残り時間、CoreAudio 音声出力切替、HDMI/DisplayPort 音量固定ガード |
| | 音声・翻訳 | 端末内完結 `SFSpeechRecognizer`（`requiresOnDeviceRecognition = true`、日英切替）＋ macOS 15+ `TranslationSession` ローカル翻訳 |

---

## ビルド ＆ パッケージング手順（Command Line Tools 単体）

Xcode 本体は不要で、**Xcode Command Line Tools**（Swift 6.1+ / macOS 14+ SDK）のみでビルドできます。成果物はすべてリポジトリ内の `.build/` および `./build/` に出力されます（`~/Downloads` とは分離されています）。

```bash
# 1. リリースビルド & セルフチェック実行
swift build -c release
swift run -c release MacNoPocketCoreCheck
swift run -c release MacNoPocketProductivityCheck
swift run -c release MacNoPocketLiveSystemCheck

# 2. .app バンドル生成（./build/MacNoPocket.app）
./scripts/build_app.sh
```

### TCC 権限リセットを防ぐ自己署名コード署名手順（推奨）

デフォルトのアドホック署名（`codesign --sign -`）では、再ビルドのたびに `cdhash` が変化し、macOS のプライバシー許可（カレンダー・マイク・音声認識・オートメーション等）がリセットされます。日常利用する場合は、以下の手順でローカルの自己署名コード署名証明書を一度だけ作成してください：

1. **キーチェーンアクセス** を開く。
2. メニューバーから **キーチェーンアクセス → 証明書アシスタント → 証明書を作成...** を選択。
3. 名前を例として `MacNoPocket Local Signing`、固有名のタイプを **自己署名ルート**、証明書のタイプを **コード署名** に設定して作成。
4. 証明書名を指定してビルドを実行：

```bash
CODESIGN_IDENTITY="MacNoPocket Local Signing" ./scripts/build_app.sh
```

5. 生成された `./build/MacNoPocket.app` を `/Applications` にコピーして起動してください。

---

## ローカル AI / IDE ステータス連携の使い方

`MacNoPocket` は以下のユーザー専用パス（パーミッション `0700` / `0600`）でローカルステータスをイベント駆動待受します（アイドル CPU 0%）：

- Unix Domain Socket: `~/Library/Application Support/MacNoPocket/status.sock`
- JSON フォールバックファイル: `~/Library/Application Support/MacNoPocket/status.json`

### 付属スクリプトによる送信例

```bash
# 実行中ステータス（進捗 68%）を送信
./scripts/send_dev_status.sh running "Claude Code" "リリースビルド検証" "MacNoPocketLiveSystemCheck 実行中" 68

# 完了ステータスを送信
./scripts/send_dev_status.sh completed "Xcode CLI" "MacNoPocket.app" "ビルド＆署名完了" 100
```

対応 `state`: `started` / `running` / `idle` / `completed` / `error`  
最大ペイロードサイズ: `64 KB`（超過・不正 UTF-8・破損 JSON は安全に無視されます）。

---

## 公開 API の制約事項

本アプリはプライベート API（`MediaRemote.framework` / `CAFilter` / `CABackdropLayer` 等）を一切使用しないため、以下の macOS 公開 API 仕様上の制約があります：

- **音楽連携**: Apple Music と Spotify の起動中プロセスのみを AppleEvents 経由で制御します（ブラウザ再生や非対応プレイヤーは対象外）。
- **HDMI / DisplayPort 出力の音量**: macOS CoreAudio 公開 API 上で音量書き込み不可（`AudioObjectIsPropertySettable == false`）な外部モニターは音量変更を無効化し、理由を UI に表示します。
- **Bluetooth 機器（AirPods 等）の詳細バッテリー**: macOS 公開 API からは取得できないため表示せず、UI 上に制約を明記しています。
- **macOS 14 でのローカル翻訳**: `Translation` フレームワーク（`TranslationSession`）は macOS 15 以降のみ対応のため、macOS 14 ではオンデバイス文字起こしのみ利用可能です（翻訳言語パック未導入時は導入手順を案内）。
- **macOS 14–15 の背景質感**: `NSGlassEffectView` は macOS 26 Tahoe 以降のみ存在するため、macOS 14–15 では `NSVisualEffectView`（`.hudWindow`）へ自動フォールバックします。

---

## 検証状況（CI 検証済み vs 実機未検証）

### GitHub Actions（`macos-26` + `macos-15`）で検証済み
- Swift 6 リリースビルド（警告 0・エラー 0）および `.app` バンドル生成・`plutil -lint`・`codesign --verify --deep --strict`
- `MacNoPocketCoreCheck`: ノッチ座標計算（負座標マルチディスプレイ含む）、ステータスバー内完全格納（`38pt` / `32pt` ノッチ・`24pt` 外部画面で下側はみ出し 0pt）、Haptic クールダウン、自動縮小抑止ガード、同心角丸計算
- `MacNoPocketProductivityCheck`: 一時置き場の参照専用削除、クリップボードのオプトイン初期 OFF・パスワードアプリ＆秘匿タイプ除外・保持上限プルーニング、定型文プレースホルダ展開、Vision OCR（実 PNG 認識）、ImageIO 形式変換＆連番保存（JPEG / TIFF / HEIC）、PDFKit 結合＆元ファイル不変検証
- `MacNoPocketLiveSystemCheck`: ポモドーロのスリープ後 `Date` 差分整合、会議 URL 抽出（Zoom / Meet）、`AF_UNIX` ソケット `0700`/`0600` 実送受信＆64KB/不正 UTF-8/破損 JSON 耐性、メディア進捗補間＆パレット決定性、IOKit/CoreAudio 安全列挙、天気の初期 OFF・通信ゼロ・Open-Meteo JSON パース・30分/60分 TTL キャッシュ、低電力モード Timer Coalescing パラメータ

### 実機 Mac で未検証（ヘッドレス CI 環境の制約による）
- **Liquid Glass 実屈折・視認性**: 実機 macOS 26 WindowServer での背後ウィンドウ屈折と各種壁紙／ウィンドウ上のコントラスト確認
- **物理ハードウェア・マルチディスプレイ**: 実機 MacBook ノッチとの重なり精度、クラムシェル開閉、ディスプレイ着脱、フルスクリーン Space 遷移
- **Force Touch トラックパッド Haptic ＆ ホバー操作感**: 実機での振動強度・ホバー遅延・ドラッグ＆ドロップのスプリングローディング
- **TCC 権限ダイアログ ＆ 実アプリ連携**: Apple Music / Spotify の実制御、EventKit 実カレンダー、実マイクでのオンデバイス音声認識・翻訳言語パック、CoreAudio 実デバイス切替・HDMI モニター音量固定、IOKit 実バッテリー残量
- **実機待機時 CPU ＆ エネルギー影響（Activity Monitor）**: 実機でのアイドル CPU 0–1% 計測
- **天気機能の実ネットワーク疎通**: 有効化＋都市名設定時の Open-Meteo HTTPS 実通信
