# TODO: screen-capture-mcp-server

作成日: 2026-07-10
生成元: planning-tasks
設計書: docs/DESIGN_DETAIL.md（概要は docs/DESIGN.md）

## 概要

Claude Code から `/capture-screen`（ネイティブピッカーで対象選択）・`/capture <プロンプト>`（キャプチャして画像＋プロンプト送信、未選択なら自動でピッカー起動）を使えるようにする、macOS 専用・Swift 単体バイナリの MCP サーバーを実装する。Ports & Adapters 構成（MCP Server 層 → Application 層 → Domain 層、Infrastructure 層がポートを実装）で、外界 I/O（ピッカー・キャプチャ・オーバーレイ）は DI 可能な3プロトコルに切り出す。

## 実装タスク

### フェーズ1: 基盤構築

- [x] `Package.swift` を作成（`swift-tools-version: 6.0`、`platforms: [.macOS(.v14)]`、`modelcontextprotocol/swift-sdk` を `from: "0.11.0"` で依存追加、executable target `ScreenCaptureMCP`、test target `ScreenCaptureMCPTests`）
- [x] `Sources/ScreenCaptureMCP/{MCPServer,Application,Domain,Infrastructure}/` と `Tests/ScreenCaptureMCPTests/Fakes/` のディレクトリ雛形を作成（DESIGN_DETAIL.md#ディレクトリ構造案）
- [x] `swift build` が空実装で通ることを確認
- [x] `.github/workflows/test.yml` で `swift build && swift test` を CI 実行するよう設定（DESIGN_DETAIL.md#CI統合。単体・統合テストのみ対象、手動E2Eは含めない）

### フェーズ2: Domain 層（SelectionState / CaptureTarget / TargetKind / Capture / PickerOutcome / CaptureOutcome / ポート定義）

- [x] [RED] `SelectionStateTests`: 初期状態は未選択（`isSelected == false`, `currentTarget == nil`）であるテストを作成
- [x] [GREEN] `SelectionState` を実装（初期状態のみ）
- [x] [RED] `SelectionStateTests`: `select(_:)` で `currentTarget` が更新され `isSelected == true` になるテスト、選び直し（2回目の `select`）で新しい対象に置き換わるテスト、`clear()` で未選択に戻るテストを作成
- [x] [GREEN] `select` / `clear` / `isSelected` を実装
- [x] [REFACTOR] `SelectionState` の命名・構造を整理（最小構成のため追加変更なしと判断）
- [x] `CaptureTarget`（`osIdentifier` / `kind` / `displayName`, `Equatable` / `Hashable`）、`TargetKind`（`.window` / `.display`）、`Capture`（`imageData` / `mimeType` / `takenAt`）を値型として実装（DESIGN_DETAIL.md#データスキーマ詳細。単純な値型のため RED/GREEN は割愛し、`Equatable` の等価性のみ軽く単体テストで確認する）
- [x] [RED] `CaptureTarget` の等価性テスト（全フィールド一致で等価、いずれか不一致で非等価）を作成
- [x] [GREEN] 上記を満たす実装を確認・調整
- [x] `ContentPicking` / `ScreenCapturing` / `OverlayPresenting` プロトコルと `PickerOutcome` / `CaptureOutcome` / `CaptureHandle` を `Domain/` に定義（DESIGN_DETAIL.md#テスト戦略具体, #データスキーマ詳細。プロトコル宣言自体はテスト対象外。`CaptureHandle` は設計時の `fileprivate` 具象型からマーカープロトコル + Infrastructure側具象型に修正し実装、DESIGN_DETAIL.md も追随更新済み）
- [x] [REVIEW] フェーズ実装の簡易セルフレビューと修正（architecture-guard: 違反0件、review-tdd: fatal 0件・low 1件は記録のみ）
- [x] [CHECK] lint/format/build の実行と確認（`swift build` / `swift test` 6件green）

### フェーズ3: Application 層 - `SelectTargetUseCase`

- [x] `Tests/Fakes/FakeContentPicker.swift`（あらかじめ設定した `PickerOutcome` を返す手書きスタブ）、`Tests/Fakes/FakeOverlayPresenter.swift`（`show`/`hide` 呼び出しを記録するスパイ）を作成（DESIGN_DETAIL.md#テストダブル方針）
- [x] [RED] `SelectTargetUseCaseTests`: `FakeContentPicker` が `.selected` を返すとき、`SelectionState` が更新され `FakeOverlayPresenter.show` が呼ばれ、"Selected: <name>" 相当のメッセージが返るテストを作成
- [x] [GREEN] 上記を満たす `SelectTargetUseCase` を実装
- [x] [RED] `.cancelled` のとき `SelectionState` が変更されず、キャンセル文言が返るテスト、既存選択がある状態でキャンセルしても直前の選択が維持されるテストを作成
- [x] [GREEN] キャンセル分岐を実装
- [x] [RED] `.failed(Error)` のとき `isError: true` 相当でエラー理由を含むメッセージが返るテストを作成
- [x] [GREEN] 失敗分岐を実装
- [x] [REFACTOR] `SelectTargetUseCase` の分岐整理（switch式のみで簡潔なため追加変更なしと判断）
- [x] [REVIEW] フェーズ実装の簡易セルフレビューと修正（architecture-guard: 違反0件、review-tdd: fatal 0件・low 2件は記録のみ〔FakeContentPicker.presentCallCount/FakeOverlayPresenter.hideCallCountが未使用〕）
- [x] [CHECK] lint/format/build の実行と確認（`swift build` / `swift test` 10件green）

### フェーズ4: Application 層 - `CaptureUseCase`

- [x] `Tests/Fakes/FakeScreenCapturer.swift`（あらかじめ設定した `CaptureOutcome` を返す手書きスタブ）を作成
- [x] [RED] `CaptureUseCaseTests`: 選択済み状態で `FakeScreenCapturer` が `.captured` を返すとき、`FakeOverlayPresenter.hide` → `.capture` → `FakeOverlayPresenter.show` の順で呼ばれ、image content が返るテストを作成（DESIGN_DETAIL.md フローB「選択済み」経路）
- [x] [GREEN] 選択済み・キャプチャ成功の経路を実装
- [x] [RED] 未選択状態で `FakeContentPicker` が `.selected` を返すとき、自動的にピッカーが呼ばれてから同じキャプチャ処理に合流し image content が返るテストを作成（UC-02 代替フロー 2a）
- [x] [GREEN] 未選択時の自動ピッカー起動→合流の経路を実装
- [x] [RED] 未選択状態で `FakeContentPicker` が `.cancelled` を返すとき、`FakeScreenCapturer` が一切呼ばれず「No target selected; capture skipped.」相当のメッセージが `isError: false` で返るテストを作成
- [x] [GREEN] 未選択・キャンセル経路を実装
- [x] [RED] 選択済み状態で `FakeScreenCapturer` が `.targetUnavailable` を返すとき、`SelectionState.clear()` が呼ばれ、ピッカー再提示に1回だけフォールバックするテスト（再提示後に選択確定すれば成功、再提示後もキャンセルなら「未選択」メッセージで終了）を作成（UC-02 代替フロー 4a）
- [x] [GREEN] 対象消失時の自動フォールバック経路を実装
- [x] [RED] `FakeScreenCapturer` が `.captureFailed(.permissionDenied)` を返すとき、オーバーレイが再表示され、`PermissionGuidance` の権限案内メッセージ（システム設定の許可手順を含む）が `isError: true` で返るテストを作成（UC-04、DESIGN_DETAIL.md の `CaptureFailureReason` 定義を参照）
- [x] [GREEN] `.permissionDenied` 分岐（権限案内メッセージの組み立て）を実装
- [x] [RED] `FakeScreenCapturer` が `.captureFailed(.other(underlying:))` を返すとき、オーバーレイが再表示され、元エラーの説明を含む汎用エラーメッセージが `isError: true` で返る（権限案内文言にはならない）テストを作成
- [x] [GREEN] `.other` 分岐（汎用エラーメッセージの組み立て）を実装
- [x] [REFACTOR] `CaptureUseCase` の分岐整理（`selectThenCapture` / `captureAndRespond` に分割し、`allowFallback` フラグで1回限りのフォールバックを表現。フェーズ2/3にも retrofit が波及: `SelectionState`/`SelectTargetUseCase` が `CaptureHandle` も保持するよう修正、DESIGN_DETAIL.md も追随更新〔P2〕）
- [x] [REVIEW] フェーズ実装の簡易セルフレビューと修正（architecture-guard: 違反0件。review-tdd: high 0件のため非fatal、medium 1件・low 4件は記録のみ〔medium: `allowFallback=false` の「1回のみ」制約自体を検証するテストが無い＝mutation耐性なし。将来のフェーズや個別対応で追加を検討〕）
- [x] [CHECK] lint/format/build の実行と確認（`swift build` / `swift test` 17件green）

### フェーズ5: MCP Server 層（ツール定義・ハンドラ）

- [x] [RED] `ToolDefinitions` のテスト: `ListTools` ハンドラが `select_target` / `capture` の2ツール（DESIGN_DETAIL.md#API設計 の name/description/inputSchema）を返すテストを作成
- [x] [GREEN] `ToolDefinitions.swift` を実装
- [x] [RED] `ToolHandlers` のテスト: `CallTool` に `select_target` を渡すと `SelectTargetUseCase` が呼ばれ結果が `CallTool.Result` にマッピングされるテスト、`capture` を渡すと `CaptureUseCase` が呼ばれ image content が正しくマッピングされるテスト、未知のツール名で `isError: true` の `"Unknown tool: <name>"` が返るテストを作成（フェイク3ポートを注入した実 UseCase を使用）
- [x] [GREEN] `ToolHandlers.swift` を実装（UseCase への委譲のみ、ロジックを持たせない）
- [x] [REFACTOR] MCP Server 層の責務が薄いアダプタに留まっているか整理（architecture-guardでも確認済み、追加変更なし）
- [x] [REVIEW] フェーズ実装の簡易セルフレビューと修正（architecture-guard: 違反0件。review-tdd: high 0件のため非fatal、medium 1件・low 3件は記録のみ〔medium: `capture`ツールが`.message(_, isError: true)`を返すケース（権限不足等）のisError転送を検証するToolHandlersテストが無い。将来のフェーズや個別対応で追加を検討〕）
- [x] [CHECK] lint/format/build の実行と確認（`swift build` / `swift test` 23件green）

### フェーズ6: Infrastructure 層（実アダプタ）

外部 I/O（ScreenCaptureKit のピッカー・キャプチャ、AppKit のウィンドウ描画）は人手のクリック操作とネイティブ UI 描画を伴い、自動テストで再現できない（DESIGN.md#テスト戦略方針）。そのため本フェーズは RED/GREEN を適用せず、[FEASIBILITY.md](./FEASIBILITY.md) の PoC で実証済みの API 呼び出し（`SCContentSharingPicker` / `SCScreenshotManager.captureImage` / `NSApplication` + `NSWindow`）をアダプタとして実装し、手動確認で担保する。

- [x] `ContentPickerAdapter`（`ContentPicking` 準拠）を実装。`SCContentSharingPicker.shared` の提示・observer コールバックを `PickerOutcome` に変換する（PoC の `PickerCoordinator` の構成を踏襲）
- [x] `ScreenCaptureAdapter`（`ScreenCapturing` 準拠）を実装。`SCScreenshotManager.captureImage(contentFilter:configuration:)` を呼び、`CGImage` を PNG エンコードして `Capture` にする。対象消失・権限不足のエラーを `CaptureOutcome` の該当 case に分類する（DESIGN_DETAIL.md#エラー戦略具体。実装中に判明した macOS 15.2+ の `includedWindows`/`includedDisplays` API 依存を DESIGN.md/DESIGN_DETAIL.md/Package.swift に反映済み）
- [x] `SelectionOverlayWindow`（`OverlayPresenting` 準拠）を実装。`.borderless` / `level = .floating` / `ignoresMouseEvents = true` の `NSWindow`。ウィンドウ選択時は `Timer`（300ms 間隔）で対象フレームをポーリング追従、ディスプレイ選択時は静的フレーム固定（DESIGN_DETAIL.md#オーバーレイの実装方針。`show`/`hide` は実装中に判明した理由で async 化）
- [x] 標準エラー出力へのログ関数（`logErr`、PoC を踏襲）を Infrastructure 共通ユーティリティとして実装し、標準出力への出力が無いことを確認（JSON-RPC フレーミング破損防止）
- [x] 手動確認（実機、`claude mcp add` → `/mcp` 承認 → 実ツール呼び出し）: `select_target` でウィンドウ（Vivaldi、アプリ名＋タイトル込み）を選択→確定できることを確認。**未検証**: ピッカーのキャンセル経路、ディスプレイ選択
- [x] 手動確認: `capture` で選択済みウィンドウの実際の画面内容が PNG 画像として正しく返り、Claude Code 側で画像として認識されることを確認。**未検証**: ディスプレイのキャプチャ
- [x] 手動確認: `hide()`→`capture()`→`show()` がエラーなく完了し、撮影結果に枠線オーバーレイが写り込んでいないことを確認。**未検証**: ウィンドウ移動時の枠線追従の目視確認（Timer ポーリングのロジック自体はレビュー済みだが、実際に動かして確認していない）
- [x] [REVIEW] フェーズ実装の簡易セルフレビューと修正（architecture-guard: 違反0件。review-tdd: retrofit箇所はok、Infrastructure本体はテスト対象外として明示的にスコープ外）
- [x] [CHECK] lint/format の実行と確認（実機依存のため build のみ、テストは対象外。`swift build` warning のみで success）

### フェーズ7: 統合・ブートストラップ・配布

- [x] `main.swift` を実装: `NSApplication.shared` をメインスレッドで起動（`.accessory` ポリシー）、`Server`（`select_target`/`capture` ツールを実 Infrastructure アダプタで DI）を非同期タスクで `StdioTransport` 起動（PoC の構成を踏襲、DESIGN_DETAIL.md#コンポーネント間の通信。`ContentPickerAdapter`/`SelectionOverlayWindow` は両UseCaseで共有する単一インスタンスとして DI（別インスタンスだとオーバーレイ状態が分裂するバグになるため）
- [x] `.claude/commands/capture-screen.md` を作成（DESIGN_DETAIL.md#スラッシュコマンド定義の内容そのまま）
- [x] `.claude/commands/capture.md` を作成（同上、`$ARGUMENTS` 込み）
- [x] `swift build -c release` でリリースビルドが成功することを確認
- [x] [REVIEW] フェーズ実装の簡易セルフレビューと修正（architecture-guard: 違反0件。実機で select_target→capture の一連が実際の Claude Code セッションから動作することを確認済み）
- [x] [CHECK] lint/format/build の実行と確認（`swift build -c release` success、`swift test` 23件green）

### フェーズ8: 品質保証（テスト・CI・検証手順）

- [x] [STRUCTURAL] Domain/Application/MCPServer 層のコード整理（動作変更なし。命名・ファイル分割の最終調整）。全ファイルを確認し、Domain各ファイル最大16行・Application最大51行・MCPServer最大30行と小さく単一責務に収まっているため、追加の構造変更は不要と判断
- [x] 全テスト実行と確認（`swift test`。単体: `SelectionState`/`SelectTargetUseCase`/`CaptureUseCase`、統合: `ToolHandlers`。23件green）
- [x] CI（フェーズ1で設定した GitHub Actions）が green であることを確認。**注記**: 本プロジェクトに GitHub remote が無く push していないため、実際に GitHub Actions 上で実行されたわけではない。ワークフローYAMLの構文検証（`python3 -c "import yaml; yaml.safe_load(...)"`）とローカルでの `swift build && swift test` 成功で代替確認した。push はユーザー手動（DESIGN_DETAIL.mdの範囲外方針どおり）
- [x] G1 検証（手動）: `/capture-screen` でピッカー表示・選択・「Selected: ...」応答を確認（DESIGN_DETAIL.md#検証手順）。実機で確認済み（アプリ名＋ウィンドウタイトル込みで正しく表示）
- [x] G2 検証（手動）: 選択済み状態で `/capture <プロンプト>` を実行し、画像＋プロンプトが同一ターンで解釈されることを確認。実機で確認済み
- [x] G3 検証（手動）: 未選択状態で `/capture <プロンプト>` を実行し、自動ピッカー起動→そのままキャプチャを確認。実機で確認済み（新規プロセスで別ウィンドウを選択→そのままキャプチャ成功）
- [x] G4 検証（手動）: ピッカーキャンセル時にキャプチャされず、直前の選択が維持されることを確認。実機で確認済み（キャンセル後の `capture` が同一の直前選択を再キャプチャ）
- [x] G5 検証（手動）: 選択中対象のウィンドウ移動に枠線オーバーレイが追従することを確認。**当初の想定（ウィンドウ移動への追従）は未実施のまま**だが、実機検証を通じてより重大な不具合（対象ウィンドウが他アプリの背後に隠れても枠線が最前面に残り続け、前面アプリの邪魔になる）をユーザー報告により発見し修正した（下記 REVIEW 参照）。ディスプレイ選択時に他アプリを全画面表示しても問題ないことも実機確認済み
- [ ] G6 検証（手動）: 画面録画権限を意図的に無効化した状態で権限案内が返ることを確認。**未実施**。システム設定で本プロセスの画面録画権限を明示的に拒否する操作は、他アプリの権限設定にも触れうる操作のため本セッションでは見送った。`CaptureFailureReason.permissionDenied` の分岐自体は単体テストで検証済み（フェーズ4）
- [x] G_MANUAL_E2E 検証（手動）: `claude mcp add` → `/mcp` 承認 → `/capture-screen` → `/capture` → 選び直し → `/capture` の一連を、ツール名を直接指定せずスラッシュコマンドのみで通しで確認。`Skill` 経由で `capture-screen`/`capture` の両コマンドを実行し、意図した MCP ツール呼び出し指示（`.claude/commands/*.md` の本文）に正しく展開されることを確認
- [x] [REVIEW] フェーズ実装の簡易セルフレビューと修正
  - architecture-guard（プロジェクト全体）: 違反0件
  - review-quality（プロジェクト全体）: high 1件・medium 2件・low 2件
    - **high（修正済み）**: `select_target` がピッカー起動失敗時も常に `isError: false` を返しており、DESIGN_DETAIL.md の仕様（起動失敗時 `isError: true`）に反していた。`SelectTargetUseCase` の戻り値を `String` から `SelectTargetUseCaseResult(message:isError:)` に変更し、`ToolHandlers` での転送も修正。TDDで対応（テスト2件追加、全体24件green）
    - **medium 2件（記録のみ、対応せず）**: `Capture.takenAt` が書き込み専用で未使用／`OverlayPresenting.show` の `handle` 引数が未使用。DESIGN_DETAIL.md 上は意図的な設計として明記済みのため、他フェーズと同じ方針で修正せず記録に留める
    - **low 2件（記録のみ）**: `handleCallTool` の命名／`Capture.mimeType` が実質定数。いずれも確信度低・意図的な設計判断の範囲内と判断
  - **ユーザー報告バグ（修正済み）**: 選択中ウィンドウが他アプリの背後に隠れても枠線オーバーレイが最前面に残り、前面アプリの邪魔になる不具合。固定 `level = .floating` をやめ、ポーリングのたびに対象ウィンドウの実際の `kCGWindowLayer` を反映し `order(.above, relativeTo:)` で対象ウィンドウの直上にのみ重ねる方式に修正。実機でウィンドウ被覆時・ディスプレイ選択時の全画面表示の両方を確認済み。DESIGN_DETAIL.md のオーバーレイ実装方針を追随更新
- [x] [CHECK] lint/format/build の実行と確認（`swift build -c release` success、`swift test` 24件green）

**フェーズ N-b（UI/UX 仕上げ）は対象外**: 本プロダクトは CLI/ネイティブ GUI のみで Web/モバイル Web を持たないため省略する。

### フェーズ9: capture スキル統合 + end_capture 実装

`.claude/commands/capture.md` / `capture-screen.md` の2コマンドを、単一スキル `capture`（`$ARGUMENTS` の最初の単語で `switch`/`exit`/デフォルトに分岐）に統合し、新規機能「キャプチャセッションの終了」（`/capture exit`）を追加する。

- [x] `Tests/.../Fakes/FakeOverlayPresenter.swift` に `dismiss()`/`dismissCallCount` を追加
- [x] `Domain/OverlayPresenting.swift` に `dismiss() async` を追加（`hide()` とは意味を分離: `hide()`=一時的、`dismiss()`=セッション終了の完全撤去）
- [x] `Infrastructure/SelectionOverlayWindow.swift` に `dismiss()` を実装（Timer invalidate・window/trackedTarget を nil 化。外部I/OのためTDD対象外、手動確認）
- [x] [RED] `EndCaptureUseCaseTests.swift` 新規: 選択済み時に選択解除+dismiss、未選択時も冪等にdismissする2ケース
- [x] [GREEN] `Application/EndCaptureUseCase.swift` + `EndCaptureUseCaseResult.swift` を実装
- [x] [RED] `ToolDefinitionsTests.swift` を3ツール構成に更新、`end_capture` の description/空スキーマ検証を追加
- [x] [GREEN] `ToolDefinitions.swift` に `endCapture` を追加
- [x] [RED] `ToolHandlersTests.swift` の既存4テストに `endCaptureUseCase:` 引数を追加、`end_capture` ルーティングテストを新規追加
- [x] [GREEN] `ToolHandlers.swift` に `"end_capture"` ケースを追加
- [x] `main.swift` の DI に `EndCaptureUseCase` を追加（既存の共有 `overlayPresenter` インスタンスを利用）
- [x] `.claude/skills/capture/SKILL.md` を新規作成（switch/exit/デフォルトの3分岐を自然文で記述）、`.claude/commands/capture.md` `capture-screen.md` を削除
- [x] [REVIEW] architecture-guard 実行（違反0件）
- [x] [CHECK] `swift build -c release` / `swift test` 全件green
- [x] G_MANUAL_E2E 再検証（手動）: 新スキルで `/capture`（デフォルト分岐→captureツール）→ `/capture exit`（end_captureツール、「Capture session ended...」を確認）→ `/capture <プロンプト>`（未選択状態から自動ピッカー起動→選択→キャプチャ成功、G7の回帰確認）を実機確認
- [x] [REVIEW] フェーズ実装の簡易セルフレビューと修正（architecture-guard: 違反0件。review-quality等の追加観点は変更規模に対して過剰と判断し省略）
- [x] [CHECK] 最終 lint/format/build の実行と確認（`swift build -c release` success、`swift test` 28件green）

## 実装ノート

### MUSTルール遵守事項
- TDD: RED → GREEN → REFACTOR → REVIEW → CHECK サイクルを厳守（フェーズ6の Infrastructure 実装のみ、外部 I/O のため例外として手動確認に置き換える。理由は各タスク直前に明記済み）
- REVIEW: 各フェーズ完了時に簡易セルフレビューを実施し、問題があればその場で修正
- CHECK: REVIEW後に lint/format/build を実行して最終確認
- Tidy First: 構造変更と動作変更を分離
- コミット: `[BEHAVIORAL]` または `[STRUCTURAL]` プレフィックス必須
  - `[BEHAVIORAL]`: 動作を変更するコミット（機能追加、バグ修正、テスト追加）
  - `[STRUCTURAL]`: 動作を変更しないコミット（リファクタリング、フォーマット、コメント追加）

### 参照ドキュメント
- 概要設計: docs/DESIGN.md
- 詳細設計: docs/DESIGN_DETAIL.md
- 技術検証（PoC）: docs/FEASIBILITY.md
- ドメインモデル: docs/DOMAIN_MODEL.md, docs/GLOSSARY.md
