# DESIGN.md（概要設計）

## 目的

Claude Code で開発作業をしながら、操作中の画面をシームレスに見せて質問できるようにする。手動でスクリーンショットを撮ってプロンプトに貼り付ける手間を無くし、単一スキル `capture` の `/capture switch` で対象を選び、`/capture <プロンプト>` でその対象の最新スクショとプロンプトを同一ターンで送れるようにする。`/capture exit` でキャプチャセッションを終了できる。

## スコープ

**含む**（詳細: [USER_STORIES.md](./USER_STORIES.md) Must/Should）:
- ネイティブピッカー（Zoom の画面共有選択に相当）によるウィンドウ／ディスプレイの選択
- 選択中対象の枠線オーバーレイ表示
- 選択対象のキャプチャと、MCP tool result（画像 content）としての返却
- 未選択時に `/capture` を実行した場合の、ピッカー自動起動からそのままキャプチャまでの一連の流れ
- 画面録画権限が不足している場合の権限案内
- キャプチャセッションの終了（選択解除・オーバーレイの完全な非表示）

**含まない**（[USER_STORIES.md](./USER_STORIES.md) Won't、および US-008 相当）:
- 任意の矩形領域のキャプチャ
- プロンプト送信毎の hook 全自動添付
- Windows / Linux 対応
- 動画・連続キャプチャ・画像の保存/履歴管理

## 主要コンポーネント

単一プロセス・単一バイナリで完結する（[FEASIBILITY.md](./FEASIBILITY.md) の PoC で裸バイナリ構成が実機で成立することを確認済み）。

```mermaid
flowchart TB
    subgraph ClaudeCode["Claude Code (MCP ホスト)"]
        SkillDef["capture スキル (.claude/skills/capture/SKILL.md)\n$ARGUMENTS の最初の単語で switch/exit/デフォルトに分岐"]
    end

    subgraph Process["screen-capture-mcp-server プロセス（1バイナリ）"]
        direction TB
        MCP["MCP Server 層\n(stdio, swift-sdk)\nselect_target / capture / end_capture ツール"]
        App["Application 層\nSelectTargetUseCase / CaptureUseCase / EndCaptureUseCase"]
        Domain["Domain 層\nSelectionState / CaptureTarget / Capture"]
        Infra["Infrastructure 層\nContentPickerAdapter / ScreenCaptureAdapter / SelectionOverlayWindow"]

        MCP --> App --> Domain
        App --> Infra
        Infra --> Domain
    end

    subgraph OS["macOS"]
        Picker["SCContentSharingPicker\n(システム提供ピッカー UI)"]
        SCK["ScreenCaptureKit\n(SCScreenshotManager)"]
        WS["WindowServer\n(NSWindow オーバーレイ描画)"]
    end

    SkillDef -- "stdio (JSON-RPC)" --> MCP
    Infra -- present/observe --> Picker
    Infra -- captureImage --> SCK
    Infra -- NSWindow --> WS
```

**レイヤーと依存方向**（低結合方針に準拠。外部（不安定）→ ドメイン（安定）の一方向）:

| 層                | 責務                                                                                     | 主なファイル      |
| ----------------- | ---------------------------------------------------------------------------------------- | ----------------- |
| MCP Server 層     | stdio 経由のツール呼び出しを受け、Application 層へ委譲する                               | `MCPServer/`      |
| Application 層    | ユースケースの手順を組み立てる（Infrastructure のポートを呼び、Domain の状態を更新する） | `Application/`    |
| Domain 層         | `SelectionState` の状態遷移など、外部 I/O を持たない純粋なロジック                       | `Domain/`         |
| Infrastructure 層 | ScreenCaptureKit / AppKit という外界 I/O を抽象ポート越しに実装する                      | `Infrastructure/` |

`ContentPicking` / `ScreenCapturing` / `OverlayPresenting` の3プロトコル（ポート）は Domain 層が定義し、Infrastructure 層がそれぞれ実装（アダプタ）を提供する。これにより Application/Domain 層はテスト時にフェイク実装へ差し替えられる（外界は必ず DI）。詳細は [DESIGN_DETAIL.md#実装ガイド](./DESIGN_DETAIL.md#実装ガイド)。

## 技術選定

| 観点         | 選定                                                                              | 理由                                                                                                                                 |
| ------------ | --------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------ |
| 言語         | Swift 6                                                                           | ScreenCaptureKit / AppKit をネイティブに扱え、macOS 専用という前提と合致。PoC で Swift 6.3.2 実機ビルド・実行を確認済み              |
| MCP SDK      | `modelcontextprotocol/swift-sdk`（公式）                                          | stdio transport・image content 返却に対応済みであることを PoC で確認済み ([FEASIBILITY.md](./FEASIBILITY.md))                        |
| キャプチャ   | ScreenCaptureKit（`SCContentSharingPicker` + `SCScreenshotManager.captureImage`） | ネイティブなピッカー UI とワンショットのスクリーンショット取得 API が揃っており、要求された Zoom 風の選択体験に直結する              |
| オーバーレイ | AppKit `NSWindow`（透明・クリックスルー・`.floating` レベル）                     | ネイティブな最前面描画とクリックスルーが標準 API で実現できる                                                                        |
| 対象 OS      | macOS 15.2 (Sequoia) 以降                                                         | `SCContentSharingPicker` 自体は macOS 14+ で動くが、選択結果から表示名（アプリ名・ウィンドウタイトル）を得るための `SCContentFilter.includedWindows` / `includedDisplays` が macOS 15.2+ 限定のため（フェーズ6実装中に判明、実機 SDK ヘッダーで確認） |
| 配布形態     | 裸の単一実行ファイル（`.app` バンドル不要）                                       | PoC で `.app` バンドル化なしにピッカー提示・キャプチャ・Dock アイコン非表示（`.accessory` ポリシー）まですべて成立することを確認済み |
| 永続化       | なし（プロセスメモリ上のみ）                                                      | ドメインが単一集約・履歴管理不要（[DOMAIN_MODEL.md](./DOMAIN_MODEL.md)）であり、外部ストレージを持ち込む必要がない                   |

## データ設計（概略）

詳細は [DOMAIN_MODEL.md](./DOMAIN_MODEL.md)、用語の定義は [GLOSSARY.md](./GLOSSARY.md)。

| エンティティ/値  | 種別                 | 概要                                                            |
| ---------------- | -------------------- | --------------------------------------------------------------- |
| `SelectionState` | Entity（集約ルート） | プロセスに1つだけ存在する、現在の選択状態（未選択／選択済み）   |
| `CaptureTarget`  | Value Object         | 選択されたウィンドウ／ディスプレイ1つ（OS識別子・種別・表示名） |
| `Capture`        | Value Object         | 1回の撮影で得られる画像データ（都度使い捨て、保存しない）       |

フィールド詳細は [DESIGN_DETAIL.md#データスキーマ詳細](./DESIGN_DETAIL.md#データスキーマ詳細)。

## 非機能要件

- **セキュリティ**: ネットワーク通信を一切行わない。プロセス間通信は Claude Code との stdio のみ。画像データはツール呼び出しのレスポンスとして返すのみで、ディスクへの永続化は行わない
- **権限**: PoC の結果、`SCContentSharingPicker` での選択自体がその場のキャプチャ同意として機能し、事前の画面録画（Screen Recording）権限許可は通常不要（[FEASIBILITY.md](./FEASIBILITY.md) U-4）。権限不足時のフォールバックとして権限案内は残す
- **パフォーマンス**: ピッカーでの選択確定後、キャプチャ完了まで 5 秒以内（PoC 実測では 1920×1080 で約 3.0 秒）
- **可用性**: 選択中のウィンドウが閉じられていた場合、次回のキャプチャ要求時に自動的にピッカーへフォールバックし、プロセスを再起動せずに復旧できる
- **移植性なし**: macOS 専用。Windows/Linux 対応は行わない

## テスト戦略（方針）

外部 I/O（ピッカー提示・画面録画・WindowServer 描画）は人手のクリック操作を要し、CI で自動実行できない。そのため:

- **単体テスト（厚め）**: `SelectionState` の状態遷移、`SelectTargetUseCase` / `CaptureUseCase` / `EndCaptureUseCase` のオーケストレーション（`ContentPicking` / `ScreenCapturing` / `OverlayPresenting` をフェイクに差し替え）を中心にカバレッジを確保する
- **統合テスト（薄め）**: MCP ツール呼び出し（`tools/call` の JSON-RPC）から Application 層までを、フェイク Infrastructure で通しで検証する
- **手動 E2E（PoC と同一手法）**: 実際に `claude mcp add` で登録し、Claude Code の実セッションから `capture` スキル経由で `/capture switch` `/capture <プロンプト>` `/capture exit` を実行して確認する。CI 化はしない

## ゴール

- G1: `/capture switch` を実行すると、ネイティブピッカーが表示され、選択を確定すると選択完了のレスポンスが返る
- G2: 選択済みの状態で `/capture <プロンプト>` を実行すると、選択対象の画像とプロンプトが同一ターンでモデルに渡り、画像の内容に基づいた応答が得られる
- G3: 未選択の状態で `/capture <プロンプト>` を実行すると、自動でピッカーが表示され、選択確定後そのままキャプチャして画像＋プロンプトが渡る
- G4: ピッカーをキャンセルした場合、キャプチャは行われず、その旨のテキストが返る（未選択なら未選択のまま、選択済みなら直前の選択を維持）
- G5: 選択中は対象の周囲に枠線オーバーレイが表示され、`/capture switch` で選び直すと枠線も新しい対象へ移る
- G6: キャプチャに失敗した場合（権限不足等）、原因と対処手順を含むテキストが返る
- G7: 選択済みの状態で `/capture exit` を実行すると、選択が解除されオーバーレイが完全に非表示になる。その後 `/capture <プロンプト>` を実行すると自動でピッカーが起動し正常に復帰する
- G_MANUAL_E2E: G1〜G7 のすべてを、実際の Claude Code セッションから `capture` スキル経由（`/capture switch` `/capture <プロンプト>` `/capture exit`、内部ツール名を直接指定せず）で通しで再現できる

検証手順は [DESIGN_DETAIL.md#検証手順](./DESIGN_DETAIL.md#検証手順) を参照。
