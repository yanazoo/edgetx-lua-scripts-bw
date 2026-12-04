# EdgeTX Lua Scripts (B/W & Color Screen)

EdgeTX Lua スクリプト集です。Radiomaster Boxer（128×64 白黒液晶）および **RadioMaster TX15 MAX（480×272 カラー液晶）** に対応しています。

A growing collection of **EdgeTX Lua scripts** for Radiomaster, Jumper, and other OpenTX/EdgeTX radios.  
Scripts support both **black-and-white displays** (Radiomaster Boxer 128×64) and **color touch displays** (TX15 MAX / TX16S Mark II / Jumper T14 480×272).

## 📂 リポジトリ構成 / Repository Structure

```
SCRIPTS/
├── TOOLS/        # SYS → Tools メニューから起動するツール
├── MIXES/        # 機体ごとのスクリプト
└── TELEMETRY/    # テレメトリー画面スクリプト
```

`SCRIPTS` フォルダをSDカードのルートにコピーしてください。  
Copy the `SCRIPTS` folder directly to your radio's **SD card root**.

---

## 📜 スクリプト一覧 / Available Scripts

### 1. [ELRS_Finder.lua](SCRIPTS/TOOLS/ELRS_Finder.lua)

**種別 / Type:** Tool (`/SCRIPTS/TOOLS/`)

#### 概要 / Overview

ELRS/CRSFテレメトリーを使った**ロスト機体の方向探知ツール**です。  
An **RSSI-based lost-model finder** using ELRS/CRSF telemetry.

プロポを持って歩き回り、**グラフが高くなる方向**に進むとドローンに近づいています。グラフが高いほどビープ音が速く・高くなります。  
Walk around with your radio — the direction that **raises the graph** (and speeds up the beep) leads to the model.

#### 対応機種 / Supported Radios

| ラジオ | 画面 | 表示 |
|---|---|---|
| Radiomaster Boxer | 128×64 白黒 | ステータス1行＋リアルタイムグラフ |
| RadioMaster TX15 MAX | 480×272 カラー | ヘッダー＋大型リアルタイムグラフ |
| RadioMaster TX16S Mark II | 480×272 カラー | ヘッダー＋大型リアルタイムグラフ |
| Jumper T14 | 480×272 カラー | ヘッダー＋大型リアルタイムグラフ |

#### 画面レイアウト (480×272) / Screen Layout

```
┌──────────────────────────────────────────────────┐
│ ELRS Finder        Now: 72%        LQ:100  25mW  │
│ Src:dBm  Raw:-65.3 dBm  Avg:-67.2 dBm  Peak:80%  │
│100┌─────────────────────────────────────────────┐│
│   │- - - - - - - - - - - - - - -/\- - - - - - - ││ ← Peak ライン
│   │                           /  \              ││
│ 50│· · · · · · · · · · · · ·/· · ·\_ · · · · _/ ││
│   │___________________ ___/          \______/    ││ ← 折れ線
│  0└─────────────────────────────────────────────┘│
│ ENT: reset                      time  -->  now   │
└──────────────────────────────────────────────────┘
```

#### グラフの見方 / How to Read the Graph

- **横軸 = 時間**（右端が最新、0.05秒ごとに記録。約21秒分。Boxerは約6秒分）
- **縦軸 = 信号強度 0〜100%**（点線グリッド: 25 / 50 / 75%）
- **破線 = これまでのピーク強度**
- グラフが右肩上がり → 近づいている / 右肩下がり → 遠ざかっている

#### ビープ音 / Beep

| グラフの高さ | 間隔 | 音程 |
|---|---|---|
| 100%（高い） | 約0.1秒（速い） | 1400Hz（高い） |
| 50% | 約0.8秒 | 900Hz |
| 0%（低い） | 約1.5秒（ゆっくり） | 400Hz（低い） |

テレメトリーが無いとき・リンクが切れたとき（LQ=0）は鳴りません。

#### 信号スケール / Signal Scale

| 距離 (目安) | 強度 (%) |
|---|---|
| 〜50cm | 100% |
| 〜1m | 約82% |
| 〜2m | 約64% |
| 遠距離 | 0〜40% |

※ アンテナの向きや環境によって変わります。

#### 操作方法 / Controls

| 操作 | 動作 |
|---|---|
| `ENT` キー | グラフ・ピークをリセット |
| 自動 | 起動時に最初の受信値から計測開始 |

#### 画面の警告 / Warnings

| 表示 | 意味 | 対処 |
|---|---|---|
| `LINK LOST` | リンク切断（LQ=0）。古い値を表示しないよう計測を止めています | 最後に反応があった方向へ戻る |
| `! TX power changed` (Boxerは `PWR!`) | 送信出力が変わった（ダイナミックパワー）。RSSIの基準がずれて近づいても強度が上がらなくなります | ELRS設定で出力を固定してから `ENT` |

#### インストール / Installation

1. `ELRS_Finder.lua` を SDカードの `/SCRIPTS/TOOLS/` にコピー
2. プロポで: `SYS` 長押し → **Tools** タブ → **ELRS Finder** を実行
3. 推奨設定（ELRS 3.x / 4.x 共通、`SYS → Tools → ExpressLRS`）:
   - **TX Power**: 10〜25mW の**固定値**、**Dynamic: Off**（ダイナミックパワーだと近づくほど出力が下がり、強度が上がらなくなります）
   - **Telem Ratio**: **1:2〜1:8**（テレメトリーが速く届くほどグラフとビープの反応が速くなります）
   - 探索が終わったら元の設定に戻してください

#### 技術仕様 / Technical Details

- テレメトリーソース: `1RSS` / `2RSS`（2アンテナ受信機は強い方）→ `RSNR`（SNR）→ `RQly`（LQ）の順にフォールバック
- リンク切断判定: `RQly` = 0
- 送信出力監視: `TPWR`
- 信号スムージング: EMA α=0.70（高速追従）
- ビープは `PLAY_NOW` で即時再生（音が溜まって遅れない）
- 強度スケール: -110 dBm = 0% 〜 -43 dBm = 100%
- グラフ更新間隔: 50ms
- 調整用パラメーターはスクリプト冒頭の `Tunable parameters` にまとめています
  （`DBM_MIN` / `DBM_MAX` / `AVG_ALPHA` / `SAMPLE_TICKS` / `BEEP_SLOW` / `BEEP_FAST`）

---

### 2. [FieldNotes.lua](SCRIPTS/TOOLS/FieldNotes.lua)

**種別 / Type:** Tool (`/SCRIPTS/TOOLS/`)

#### 概要 / Overview

フライト情報をプロポから直接記録する**簡易ログツール**です。  
A **quick flight logging tool** for recording details directly from your radio.

- パック番号・状態、プロペラ種類・状態、飛行メモを記録
- `/LOGS/fieldnotes.txt` にタイムスタンプ付きで保存
- 保存後に自動終了

#### インストール / Installation

1. `FieldNotes.lua` を `/SCRIPTS/TOOLS/` にコピー
2. `SYS` 長押し → **Tools** → **Field Notes** を実行
3. 編集後、`[ Save ]` を選択して保存

**ログファイル例:**
```
2025-08-16 05:44 | Pack: 3 (Bad) | Prop: 5146 (Chipped) | Note: Wobbly
2025-08-16 05:58 | Pack: 4 (Good) | Prop: 5040 (New) | Note: Smooth
```

---

## 📥 インストール（全スクリプト共通）/ General Installation

1. このリポジトリをダウンロード:
   - **方法A:** 緑の **Code** ボタン → **Download ZIP**
   - **方法B:** `git clone` でクローン
2. `SCRIPTS` フォルダをSDカードのルートにコピー
3. スクリプトの起動場所:
   - `/SCRIPTS/TOOLS/` → **Tools メニュー**
   - `/SCRIPTS/MIXES/` → **モデルスクリプト**
   - `/SCRIPTS/TELEMETRY/` → **テレメトリー画面**

---

## 📄 ライセンス / License

[MIT License](LICENSE) — 自由に使用・改変・配布できます。クレジット表記をお願いします。  
Feel free to use, modify, and share — please credit this repository.

---

✈️ **More scripts coming soon!** / 新しいスクリプトを追加予定です！
