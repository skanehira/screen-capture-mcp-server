phase_name: "フェーズ2: Domain 層（SelectionState / CaptureTarget / TargetKind / Capture / PickerOutcome / CaptureOutcome / ポート定義）"
phase_start_sha: 113ee9b8452060bfb64ac72c24f14e17ac0c08e2
phase_tasks: |
  - [x] [RED] SelectionStateTests: 初期状態は未選択であるテストを作成
  - [x] [GREEN] SelectionState を実装（初期状態のみ）
  - [x] [RED] select/clear のテストを作成
  - [x] [GREEN] select/clear/isSelected を実装
  - [x] [REFACTOR] SelectionState の命名・構造を整理（最小構成のため追加変更なしと判断）
  - [x] CaptureTarget/TargetKind/Capture を値型として実装
  - [x] [RED] CaptureTarget の等価性テストを作成
  - [x] [GREEN] 上記を満たす実装を確認・調整
  - [x] ContentPicking/ScreenCapturing/OverlayPresenting プロトコルと PickerOutcome/CaptureOutcome/CaptureHandle を Domain/ に定義
  - [x] [REVIEW] フェーズ実装の簡易セルフレビューと修正（この後 architecture-guard/review-tdd を実行し、結果はTODO.mdに記録済み。本ファイルはレビュー起動時点のスナップショットのため事後更新はしていない）
  - [x] [CHECK] lint/format/build の実行と確認（`swift build` / `swift test` 6件green）
design_overview: |
  DESIGN.md「主要コンポーネント」: Domain 層は SelectionState の状態遷移など、外部 I/O を持たない純粋なロジック。
  DESIGN.md「データ設計（概略）」: SelectionState (Entity/集約ルート), CaptureTarget (Value Object), Capture (Value Object)。
design_overview_path: docs/DESIGN.md
design_detail: |
  DESIGN_DETAIL.md「データスキーマ詳細」: SelectionState/CaptureTarget/Capture の全フィールド定義。
  DESIGN_DETAIL.md「CaptureHandle」: Domain はマーカープロトコルのみ、具象型 (ScreenCaptureKitHandle) は Infrastructure 層 (このセッションで DESIGN_DETAIL.md を修正済み、fileprivate→protocol化)。
  DESIGN_DETAIL.md「PickerOutcome/CaptureOutcome」: Domain 層のポート戻り値。CaptureFailureReason で permissionDenied/other を区別。
  DESIGN_DETAIL.md「テスト戦略(具体)」: ContentPicking/ScreenCapturing/OverlayPresenting をプロトコル化し DI 可能にする。
design_detail_path: docs/DESIGN_DETAIL.md
related_source_files:
  - Sources/ScreenCaptureMCP/Domain/SelectionState.swift
  - Sources/ScreenCaptureMCP/Domain/CaptureTarget.swift
  - Sources/ScreenCaptureMCP/Domain/TargetKind.swift
  - Sources/ScreenCaptureMCP/Domain/Capture.swift
  - Sources/ScreenCaptureMCP/Domain/CaptureHandle.swift
  - Sources/ScreenCaptureMCP/Domain/PickerOutcome.swift
  - Sources/ScreenCaptureMCP/Domain/CaptureOutcome.swift
  - Sources/ScreenCaptureMCP/Domain/ContentPicking.swift
  - Sources/ScreenCaptureMCP/Domain/ScreenCapturing.swift
  - Sources/ScreenCaptureMCP/Domain/OverlayPresenting.swift
  - Tests/ScreenCaptureMCPTests/SelectionStateTests.swift
  - Tests/ScreenCaptureMCPTests/CaptureTargetTests.swift
related_rules_paths:
  - rules/core/tdd.md
  - rules/core/design.md
  - rules/core/testing.md
  - rules/core/commit.md
prev_phase_summary: |
  フェーズ1: SwiftPM プロジェクト雛形 (Package.swift, レイヤー別ディレクトリ, CI設定) を追加。動作するロジックはまだ無い。
poc_results: []
dev_server: null
