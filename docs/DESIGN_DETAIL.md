# DESIGN_DETAIL.md（詳細設計）

前提: [DESIGN.md](./DESIGN.md) の概要・技術選定・レイヤー構成を先に読むこと。

## コンポーネント間の通信

- **Claude Code ⇄ 本サーバー**: MCP の stdio transport（JSON-RPC 2.0、改行区切り）。同期/非同期の切り分けは MCP SDK に委ねる（`Server` は actor、`CallTool` ハンドラは `async`）
- **本サーバー内部（MCP層→Application層→Infrastructure層）**: プロセス内の直接の関数呼び出し（Swift concurrency の `async/await`）。プロセス間通信は発生しない
- **`SelectionState` への並行アクセス**: MCP SDK は `tools/call` リクエストごとに独立した `Task` でハンドラを呼ぶため、理論上は複数のツール呼び出しが重なると同一の `SelectionState`（`main.swift` の `Task` 内で捕捉した `var`）を同時に書き換えうる。Swift 6 言語モードではこれはコンパイルエラーになるが、`Package.swift` は `.swiftLanguageMode(.v5)` を採用しているため警告に留まる（[FEASIBILITY.md](./FEASIBILITY.md) の PoC で決定した言語モード）。actor によるシリアライズも検討したが、`SelectTargetUseCase` / `CaptureUseCase` の `state: inout SelectionState` シグネチャ（外部 I/O への `await` を挟みながら状態を書き換える設計）と、Swift の「actor 分離ストレージを `inout` のまま `async` 関数へ渡せない」という言語制約が根本的に相容れない。本サーバーはシングルクライアント（Claude Code の1セッション）からの逐次的なツール呼び出しのみを前提とし、MCP のツール呼び出しは通常1つの完了を待ってから次を発行するため、実運用でこの競合が顕在化する可能性は低いと判断し、対処しない（YAGNI）。将来複数クライアントやパイプライン実行に対応する必要が生じた場合に再検討する
- **本サーバー ⇄ macOS**: `SCContentSharingPicker` / `SCScreenshotManager` / `NSWindow` はいずれも同一プロセス内の Apple フレームワーク呼び出し。ピッカーの提示・選択確定は observer コールバック経由の非同期通知（[FEASIBILITY.md](./FEASIBILITY.md) の PoC で実証済み）

## API 設計

### MCP ツール一覧

| ツール名        | 対応するスキル呼び出し            | 入力                   | 出力                                                                         |
| --------------- | ----------------------- | ---------------------- | ---------------------------------------------------------------------------- |
| `select_target` | `/capture switch`       | なし（空オブジェクト） | `text` content（選択結果メッセージ）                                         |
| `capture`       | `/capture <プロンプト>` | なし（空オブジェクト） | `image` content（成功時）または `text` content（未選択のまま終了・エラー時） |
| `end_capture`   | `/capture exit`         | なし（空オブジェクト） | `text` content（終了結果メッセージ、常に `isError: false`）                  |

プロンプト文字列自体はツール引数として渡さない。スキル定義側で `$ARGUMENTS` としてユーザー発話に残し、モデルが画像とプロンプトを同一ターンで解釈する（下記スキル定義を参照）。ツールを空入力にすることで、スキーマの互換性維持が容易になる。

### `select_target` ツール仕様

```json
{
  "name": "select_target",
  "description": "Present the native window/display picker and set it as the current capture target.",
  "inputSchema": { "type": "object", "properties": {} }
}
```

**戻り値（`CallTool.Result.content`）**:
- 選択確定: `[.text("Selected: <displayName> (<kind>)")]`, `isError: false`
- キャンセル: `[.text("Selection cancelled. The previous target (if any) is unchanged.")]`, `isError: false`
- ピッカー起動失敗: `[.text("Failed to present the picker: <reason>")]`, `isError: true`

### `capture` ツール仕様

```json
{
  "name": "capture",
  "description": "Capture the current target (auto-selecting one via the picker if none is selected) and return the image.",
  "inputSchema": { "type": "object", "properties": {} }
}
```

**戻り値（`CallTool.Result.content`）**:
- キャプチャ成功: `[.image(data: <base64 PNG>, mimeType: "image/png")]`, `isError: false`
- 未選択 → ピッカーでキャンセル: `[.text("No target selected; capture skipped.")]`, `isError: false`
- 選択中の対象が消失（ウィンドウが閉じられていた）→ 自動再ピッカー → 再度キャンセル: 上記と同じ文言
- キャプチャ失敗（権限不足等）: `[.text(<PermissionGuidance のメッセージ>)]`, `isError: true`

### `end_capture` ツール仕様

```json
{
  "name": "end_capture",
  "description": "End the capture session: clear the current selection and dismiss the overlay.",
  "inputSchema": { "type": "object", "properties": {} }
}
```

キャプチャセッションを終了する。`SelectionState.clear()` で選択解除し、`OverlayPresenting.dismiss()`（一時的な `hide()` とは異なり、追従用 `Timer` の停止も含めて完全にリソースを畳む）でオーバーレイを撤去する。**冪等**: すでに未選択の状態で呼んでも `dismiss()` は実行し、エラーにはしない。

**戻り値（`CallTool.Result.content`）**:
- 選択済みだった場合: `[.text("Capture session ended. Selection cleared and overlay dismissed.")]`, `isError: false`
- 元々未選択だった場合: `[.text("No target was selected. Overlay dismissed.")]`, `isError: false`

### スキル定義

Claude Code のプロジェクトスコープ・スキル（`.claude/skills/capture/SKILL.md`）として1ファイルを配置する。**このファイルが `/capture <プロンプト>` / `/capture switch` / `/capture exit` という利用イメージと3つの MCP ツール呼び出しを繋ぐ、唯一の導線**である（仕様書に明示がなかったため、ここで設計判断として明記する）。

当初はコマンド（`.claude/commands/capture.md` + `capture-screen.md` の2ファイル）として実装したが、`capture` 単一スキルに統合し、`$ARGUMENTS` の最初の単語で分岐する体系に変更した（`~/.claude/skills/utility-create-skill/SKILL.md` に実例がある「最初の単語をキーとして扱う」パターンを踏襲）。

`.claude/skills/capture/SKILL.md`:
```markdown
---
name: capture
description: 選択中の画面/ウィンドウをキャプチャしてプロンプトと一緒に送る。「capture switch」で対象を選び直し、「capture exit」でキャプチャセッションを終了する。
argument-hint: <prompt> | switch | exit
allowed-tools: mcp__screen-capture__capture, mcp__screen-capture__select_target, mcp__screen-capture__end_capture
---

## 引数の解析

`$ARGUMENTS` の最初の単語で分岐する:

- 最初の単語が `switch` の場合: `select_target` ツールを呼び、選択結果を短く1文で報告する
- 最初の単語が `exit` の場合: `end_capture` ツールを呼び、返ってきたメッセージをそのまま伝える
- それ以外の場合: `$ARGUMENTS` 全体をプロンプトとして扱い、`capture` ツールを呼ぶ
  - 画像が返れば、その画像を使って以下のリクエストに答える
  - テキストメッセージが返った場合はそのまま伝えて終了する

注意: `switch`/`exit` という単語で始まるプロンプトはそれぞれ選択やり直し/セッション終了として扱われてしまう。

$ARGUMENTS
```

## データスキーマ詳細

すべてプロセスメモリ上のみに存在し、永続化しない。

### `SelectionState`（Domain 層、Entity・集約ルート）

| フィールド      | 型                     | 説明                                                                                                                       |
| --------------- | ---------------------- | ---------------------------------------------------------------------------------------------------------------------- |
| `currentTarget` | `CaptureTarget?`       | 現在選択中の対象。`nil` は未選択                                                                                          |
| `currentHandle` | `(any CaptureHandle)?` | 現在選択中の対象を再キャプチャするための技術的ハンドル。`currentTarget` と常に対で更新される（実装中に判明した不足分。`CaptureUseCase` が既存の選択を使って撮影する際、この値が無いと再キャプチャできないため `SelectionState` 自身に持たせる） |

| メソッド     | シグネチャ                                                             | 説明                           |
| ------------ | ----------------------------------------------------------------------- | ------------------------------ |
| `select`     | `mutating func select(_ target: CaptureTarget, handle: any CaptureHandle)` | 選択を更新する（選び直し含む） |
| `clear`      | `mutating func clear()`                                                 | 未選択に戻す（対象消失時）     |
| `isSelected` | `var isSelected: Bool { currentTarget != nil }`                         |                                |

`CaptureHandle` が Domain 層のマーカープロトコルであるため（[CaptureHandle](#capturehandledomain-層はプロトコルのみ実体は-infrastructure-層) 参照）、`SelectionState` がこれを保持しても DIP には違反しない。

### `CaptureTarget`（Domain 層、Value Object）

| フィールド     | 型                                  | 制約                                                                     |
| -------------- | ----------------------------------- | ------------------------------------------------------------------------ |
| `osIdentifier` | `String`                            | OS が発行する識別子の文字列表現。空文字不可                              |
| `kind`         | `TargetKind`（`.window` / `.display`） | ウィンドウかディスプレイかの区分                                       |
| `displayName`  | `String`                            | ユーザー向け表示名（アプリ名＋ウィンドウタイトル、またはディスプレイ名） |

`Equatable`: 全フィールド一致で等価。`Hashable`。

### `Capture`（Domain 層、Value Object）

| フィールド  | 型       | 制約                                             |
| ----------- | -------- | ------------------------------------------------ |
| `imageData` | `Data`   | PNG エンコード済みバイナリ                       |
| `mimeType`  | `String` | 常に `"image/png"`（MVP では PNG 固定）          |
| `takenAt`   | `Date`   | 撮影時刻（ログ用途のみ。レスポンスには含めない） |

### `CaptureHandle`（Domain 層はプロトコルのみ、実体は Infrastructure 層）

Domain 層は ScreenCaptureKit 型を知らない（DIP）。`CaptureHandle` は中身を持たないマーカープロトコルとして Domain 層に置き、`SCContentFilter` を保持する具象型は Infrastructure 層に置く。

```swift
// Domain/CaptureHandle.swift
protocol CaptureHandle: Sendable {}

// Infrastructure/ScreenCaptureKitHandle.swift
struct ScreenCaptureKitHandle: CaptureHandle {
    let filter: SCContentFilter
}
```

`ContentPickerAdapter` は `ScreenCaptureKitHandle` を生成して `any CaptureHandle` として返し、`ScreenCaptureAdapter` は受け取った `CaptureHandle` を `ScreenCaptureKitHandle` にダウンキャストして `filter` を取り出す。Application 層は `CaptureHandle` を「次にキャプチャする際に使う不透明な値」として扱うのみで、中身を参照しない。

### `PickerOutcome` / `CaptureOutcome`（Domain 層、ポートの戻り値）

```swift
enum PickerOutcome {
    case selected(CaptureTarget, any CaptureHandle)
    case cancelled
    case failed(Error)
}

enum CaptureOutcome {
    case captured(Capture)
    case targetUnavailable
    case captureFailed(CaptureFailureReason)
}

enum CaptureFailureReason {
    case permissionDenied
    case other(underlying: Error)
}
```

`ContentPicking.present()` は `PickerOutcome` を、`ScreenCapturing.capture(_:)` は `CaptureOutcome` を返す（[実装ガイド](#実装ガイド) のプロトコル定義を参照）。[エラー戦略](#エラー戦略具体) の各分類は、これらの `case` に1対1で対応する。

**権限不足と原因不明の切り分け**: 生の ScreenCaptureKit エラー（`SCStreamError` 等）を「権限不足かどうか」に分類する責務は Infrastructure 層の `ScreenCaptureAdapter`（実機依存のため自動テスト対象外）が持つ。分類結果を `CaptureFailureReason` という構造化された値として Application 層に渡すことで、「`.permissionDenied` なら `PermissionGuidance` 文言、`.other` なら元エラーの説明を含む汎用エラー文言」という **メッセージの出し分け自体は `CaptureUseCase`（Application 層）の責務とし、フェイクで単体テスト可能にする**。

## データフロー詳細

### フロー A: `select_target`（UC-01, UC-03 共通）

```mermaid
sequenceDiagram
    participant CC as Claude Code
    participant MCP as MCP Server層
    participant UC as SelectTargetUseCase
    participant Picker as ContentPickerAdapter
    participant OS as SCContentSharingPicker
    participant State as SelectionState
    participant Overlay as SelectionOverlayWindow

    CC->>MCP: tools/call select_target
    MCP->>UC: execute()
    UC->>Picker: present()
    Picker->>OS: present()
    Note over OS: ユーザーがピッカーで選択 or キャンセル
    OS-->>Picker: didUpdateWith(filter) または didCancelFor
    alt 選択確定
        Picker-->>UC: .selected(CaptureTarget, CaptureHandle)
        UC->>State: select(target, handle: handle)
        UC->>Overlay: show(target, handle)
        UC-->>MCP: "Selected: <name>"
    else キャンセル
        Picker-->>UC: .cancelled
        Note over UC,State: SelectionState は変更しない
        UC-->>MCP: "Selection cancelled..."
    end
    MCP-->>CC: CallTool.Result(content: text)
```

### フロー B: `capture`（UC-02 本流・代替フロー・UC-04 を統合）

```mermaid
sequenceDiagram
    participant CC as Claude Code
    participant MCP as MCP Server層
    participant UC as CaptureUseCase
    participant State as SelectionState
    participant Picker as ContentPickerAdapter
    participant Overlay as SelectionOverlayWindow
    participant Cap as ScreenCaptureAdapter
    participant OS as SCScreenshotManager

    CC->>MCP: tools/call capture
    MCP->>UC: execute()
    UC->>State: currentTarget を確認

    alt 選択済み
        Note over UC: 既存の選択をそのまま使う
        UC->>UC: captureAndRespond()（下記参照）
    else 未選択（UC-02 代替フロー 2a）
        UC->>Picker: present()
        alt 選択確定
            Picker-->>UC: .selected(target, handle)
            UC->>State: select(target, handle: handle)
            UC->>Overlay: show(target, handle)
            UC->>UC: captureAndRespond()（下記参照）
        else キャンセル
            Picker-->>UC: .cancelled
            UC-->>MCP: "No target selected; capture skipped."
            MCP-->>CC: CallTool.Result(text, isError: false)
            Note over UC: ここでフロー終了（以降のキャプチャ処理は実行しない）
        end
    end

    Note over UC,OS: captureAndRespond() の内部（選択確定時のみ到達）
    UC->>Overlay: hide()（撮影に写り込ませない）
    UC->>Cap: capture(handle)
    Cap->>OS: captureImage(contentFilter:configuration:)

    alt キャプチャ成功
        OS-->>Cap: CGImage
        Cap-->>UC: Capture(pngData)
        UC->>Overlay: show(target, handle)（再表示）
        UC-->>MCP: image content (base64 PNG)
        MCP-->>CC: CallTool.Result(image, isError: false)
    else 対象が消失している（UC-02 代替フロー 4a）
        OS-->>Cap: エラー（対象ウィンドウなし）
        Cap-->>UC: .targetUnavailable
        UC->>State: clear()
        Note over UC: Picker 提示へ戻る（上記「未選択」分岐を再実行）
    else 権限不足等（UC-04）
        OS-->>Cap: エラー（キャプチャ失敗）
        Cap-->>UC: .captureFailed(reason)
        UC->>Overlay: show(target, handle)（再表示）
        UC-->>MCP: PermissionGuidance のテキスト
        MCP-->>CC: CallTool.Result(text, isError: true)
    end
```

### フロー C: `end_capture`

```mermaid
sequenceDiagram
    participant CC as Claude Code
    participant MCP as MCP Server層
    participant UC as EndCaptureUseCase
    participant State as SelectionState
    participant Overlay as SelectionOverlayWindow

    CC->>MCP: tools/call end_capture
    MCP->>UC: execute()
    UC->>State: isSelected を確認
    UC->>State: clear()
    UC->>Overlay: dismiss()（Timer停止・ウィンドウ破棄）
    alt 選択済みだった
        UC-->>MCP: "Capture session ended. Selection cleared and overlay dismissed."
    else 元々未選択だった（冪等）
        UC-->>MCP: "No target was selected. Overlay dismissed."
    end
    MCP-->>CC: CallTool.Result(text, isError: false)
```

## エラー戦略（具体）

| エラー分類                                                      | 検出箇所                                             | 回復可能性                             | 処理                                                                                                                                                                                               |
| --------------------------------------------------------------- | ---------------------------------------------------- | -------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| ピッカーキャンセル                                              | `ContentPickerAdapter`                               | 回復可能（ユーザー起因、正常系の一部） | `SelectionState` は変更せず、キャンセル文言を `text` content（`isError: false`）で返す                                                                                                             |
| ピッカー起動失敗（`contentSharingPickerStartDidFailWithError`） | `ContentPickerAdapter`                               | 回復可能（リトライ可）                 | `isError: true` でエラー理由を返す。リトライは行わない（呼び出し側の再実行に委ねる）                                                                                                               |
| 選択対象消失（ウィンドウクローズ）                              | `ScreenCaptureAdapter`（capture 呼び出し時のエラー） | 回復可能                               | `SelectionState.clear()` を実行し、`capture` フロー内でピッカー提示にフォールバックする（リトライは1回のみ。再度消失や失敗した場合はそのままエラーを返す）                                         |
| キャプチャ失敗（権限不足）                                      | `ScreenCaptureAdapter`                               | 回復可能（ユーザー操作が必要）         | `PermissionGuidance` を組み立てて `isError: true` で返す。メッセージ: 「画面録画権限が必要です。システム設定 > プライバシーとセキュリティ > 画面収録 で許可し、MCP サーバーを再起動してください」 |
| キャプチャ失敗（原因不明）                                      | `ScreenCaptureAdapter`                               | 回復不可能                             | 元エラーの `localizedDescription` を含めて `isError: true` で返す                                                                                                                                  |
| 未知のツール名                                                  | `MCP Server層`                                       | N/A（クライアント起因）                | `isError: true` で `"Unknown tool: <name>"` を返す                                                                                                                                                 |

**リトライポリシー**: 自動リトライは「選択対象消失時の1回限りのピッカー再提示」のみ。それ以外は自動リトライせず、ユーザーがスラッシュコマンドを再実行する形に委ねる（多重ピッカー表示による混乱を避けるため）。

**ログ**: 標準出力は MCP の JSON-RPC 専用のため使用禁止。デバッグ・エラーログはすべて標準エラー出力に一行ずつ出す（PoC で採用した方式を踏襲）。

## テスト戦略（具体）

### テストダブル方針

外界に触れる3ポートをプロトコルとして抽出し、ユニット/統合テストではフェイクに差し替える（`design.md` の DI 方針に従う）。

```swift
protocol ContentPicking {
    func present() async -> PickerOutcome
}
protocol ScreenCapturing {
    func capture(_ handle: any CaptureHandle) async -> CaptureOutcome
}
protocol OverlayPresenting {
    func show(for target: CaptureTarget, handle: any CaptureHandle) async
    func hide() async
    func dismiss() async
}
```

`OverlayPresenting` のメソッドは全て `async`（`hide`/`show` は実装中に判明した補正、P2）。AppKit の `NSWindow` 操作はメインスレッドで完了させる必要があり、特に `hide()` は「キャプチャ実行前に確実に非表示が完了している」ことを呼び出し側が `await` できないと、撮影に枠線が写り込む競合状態を防げない。

**`hide()` と `dismiss()` の使い分け**（`capture` スキルへの統合時に追加）:
- `hide()`: キャプチャ直前の**一時的な**非表示。ウィンドウ追従用の `Timer` は動き続け、直後の `show()` で復帰する前提（`CaptureUseCase` のフローが依存）
- `dismiss()`: `end_capture`（`/capture exit`）専用。`Timer` を `invalidate()` し、ウィンドウを破棄し、追従対象をクリアする**完全な終了処理**。`hide()` を転用すると `Timer` が動き続けたままになり、次のポーリングで `order(.above, relativeTo:)` によって非表示にしたはずのウィンドウが再出現するリスクがあったため、別メソッドとして新設した

- `FakeContentPicker`: あらかじめ設定した `PickerOutcome`（`.selected` / `.cancelled` / `.failed`）を返す手書きスタブ
- `FakeScreenCapturer`: あらかじめ設定した `CaptureOutcome`（`.captured(Data)` / `.targetUnavailable` / `.captureFailed(.permissionDenied)` / `.captureFailed(.other(...))`）を返す手書きスタブ
- `FakeOverlayPresenter`: `show`/`hide` の呼び出し回数・引数を記録するスパイ（オーバーレイの表示/非表示タイミングを検証するため）

モックライブラリは使用しない（手書きスタブで十分な規模）。

### テストピラミッド

| レベル     | 対象                                                                                                                                       | 実行方法                          |
| ---------- | ------------------------------------------------------------------------------------------------------------------------------------------ | --------------------------------- |
| 単体テスト | `SelectionState` の状態遷移、`SelectTargetUseCase` / `CaptureUseCase` のオーケストレーション（フェイク3種を注入）                          | `swift test`                      |
| 統合テスト | `Server` の `CallTool` ハンドラ（フェイク Infrastructure を注入した `Server` に対し、実際の JSON-RPC 相当のリクエストを構築して呼び出す） | `swift test`                      |
| 手動 E2E   | 実際の ScreenCaptureKit・ピッカー・Claude Code セッションを使った通しシナリオ                                                              | 下記「検証手順」参照。CI 化しない |

### CI 統合

`swift test` はネットワークも GUI もない純粋ロジックのみを対象とするため、GitHub Actions 等の CI で実行可能。実行コマンド: `swift test`。手動 E2E は CI の対象外（ピッカーのクリック操作が必須のため）。

## 実装ガイド

### 採用パターン

- **Ports & Adapters（ヘキサゴナル）**: Domain 層が `ContentPicking` / `ScreenCapturing` / `OverlayPresenting` の3ポート（プロトコル）を定義し、Infrastructure 層がそれぞれ ScreenCaptureKit / AppKit 実装（アダプタ）を提供する
- **UseCase**: `SelectTargetUseCase` / `CaptureUseCase` / `EndCaptureUseCase` が Application 層で手順を組み立てる。MCP Server 層のハンドラは UseCase を呼ぶだけの薄いアダプタに徹する

### 使用ライブラリ

| ライブラリ                                     | バージョン制約   | 用途                                               |
| ---------------------------------------------- | ---------------- | -------------------------------------------------- |
| `modelcontextprotocol/swift-sdk`               | `from: "0.11.0"` | MCP stdio サーバー実装                             |
| ScreenCaptureKit（Apple 標準）                 | macOS 15.2+（`Package.swift` は `.v15` を宣言。表示名取得のみ `#available(macOS 15.2, *)` でガード） | ピッカー・キャプチャ                               |
| AppKit（Apple 標準）                           | -                | オーバーレイウィンドウ、`NSApplication` ランループ |
| ImageIO / UniformTypeIdentifiers（Apple 標準） | -                | PNG エンコード                                     |

### ディレクトリ構造案

```
Sources/
  ScreenCaptureMCP/
    main.swift                         # NSApplication 起動 + MCP サーバー起動のブートストラップ
    MCPServer/
      ToolDefinitions.swift            # select_target / capture / end_capture の Tool 定義
      ToolHandlers.swift               # CallTool ハンドラ（UseCase への委譲のみ）
    Application/
      SelectTargetUseCase.swift
      CaptureUseCase.swift
      EndCaptureUseCase.swift
    Domain/
      SelectionState.swift
      CaptureTarget.swift
      TargetKind.swift
      Capture.swift
      ContentPicking.swift             # プロトコル定義（ポート）
      ScreenCapturing.swift
      OverlayPresenting.swift
      CaptureHandle.swift              # マーカープロトコル
    Infrastructure/
      ContentPickerAdapter.swift       # SCContentSharingPicker のラップ
      ScreenCaptureAdapter.swift       # SCScreenshotManager のラップ
      SelectionOverlayWindow.swift     # NSWindow オーバーレイ
      ScreenCaptureKitHandle.swift     # CaptureHandle の具象型（SCContentFilter を保持）
Tests/
  ScreenCaptureMCPTests/
    SelectionStateTests.swift
    SelectTargetUseCaseTests.swift
    CaptureUseCaseTests.swift
    EndCaptureUseCaseTests.swift
    Fakes/
      FakeContentPicker.swift
      FakeScreenCapturer.swift
      FakeOverlayPresenter.swift
```

### オーバーレイの実装方針（U-5、追加の設計判断）

- ウィンドウ選択時: `SelectionOverlayWindow` は `.borderless` スタイル、`ignoresMouseEvents = true`、`isOpaque = false` の `NSWindow`。対象ウィンドウの現在位置を `Timer`（300ms 間隔）でポーリングして追従させる（Accessibility API による購読は MVP では採用しない。実装コストと必要性のバランスから、まずはポーリングで十分と判断）
- **ウィンドウ選択時の重なり順**（実機検証で判明した補正）: 当初 `level = .floating` で常に最前面に固定していたが、これだと対象ウィンドウが他アプリの背後に隠れても枠線だけが前面に残り続け、前面のアプリの邪魔になる実害を実機確認で発見した。ポーリングのたびに `CGWindowListCopyWindowInfo` から対象ウィンドウの実際の `kCGWindowLayer` を取得して `window.level` に反映し、`window.order(.above, relativeTo: <対象ウィンドウID>)` で対象ウィンドウの直上にのみ重ねる方式に修正。これにより対象ウィンドウが他アプリの背後に回ったときは枠線も一緒に隠れる。対象ウィンドウが解決できなくなった場合（閉じられた等）は `orderOut(nil)` で非表示にする
- ディスプレイ選択時: 対象ディスプレイの静的な `frame` に一致させ、`level = .floating` のまま `orderFrontRegardless()` で最前面に表示する（対象がディスプレイ全体のため、重ねる相手となる特定のウィンドウが存在しない）。実機で全画面表示中のアプリがあっても問題ないことを確認済み
- キャプチャ直前に `orderOut(nil)` で非表示、キャプチャ完了後に `orderFrontRegardless()`（ディスプレイ選択時）または次回のポーリングでの再 `order(.above, relativeTo:)`（ウィンドウ選択時）で再表示（フォーカスは奪わない）

## 検証手順

- G1 検証（手動）: Claude Code セッションで `/capture switch` を実行 → ネイティブピッカーが表示されることを目視確認 → ウィンドウまたはディスプレイを選択 → 「Selected: ...」という趣旨のレスポンスが返ることを確認
- G2 検証（手動）: G1 実行後、`/capture このウィンドウに何が表示されているか教えて` のように実行 → 選択対象の画像が同一ターンに表示され、モデルがその画像の内容を踏まえた応答をすることを確認
- G3 検証（手動）: MCP サーバーを再起動して未選択状態に戻し、`/capture 何が見える？` を実行 → 自動でピッカーが表示される → 選択 → そのままキャプチャ結果が返ることを確認
- G4 検証（手動）: `/capture switch` を実行してピッカーをキャンセル → 「キャンセルされた」旨のテキストが返り、直前の選択が変わっていないことを `/capture` の結果画像で確認
- G5 検証（手動）: `/capture switch` で対象を選択後、対象ウィンドウを画面上で移動 → 枠線オーバーレイが追従することを目視確認
- G6 検証（手動）: システム設定で本サーバーの画面録画権限を明示的に無効化した状態で `/capture` を実行 → 権限案内のテキストが返ることを確認（PoC の結果、通常は許可不要な経路のため、この検証は権限を意図的に拒否した場合のみ発生する）
- G7 検証（手動）: `/capture switch` で対象を選択後、`/capture exit` を実行 → 終了メッセージが返り、オーバーレイが非表示になることを確認 → 続けて `/capture 何が見える？` を実行 → 自動でピッカーが起動し正常にキャプチャできることを確認（`dismiss()` 後の再 `show()` の回帰確認）
- G_MANUAL_E2E 検証（手動）: 新規の Claude Code セッションで、`select_target` / `capture` / `end_capture` ツール名を一切直接指定せず、`/capture switch` → `/capture <プロンプト>` → `/capture exit` → `/capture <プロンプト>`（自動ピッカー）の順に操作し、すべて `capture` スキル経由のみで一連の体験が成立することを確認する（[FEASIBILITY.md](./FEASIBILITY.md) の PoC で用いた `claude mcp add` → `/mcp` 承認 → 実ツール呼び出し、という手法をそのまま踏襲する）

実行コマンド:
```bash
swift build -c release
claude mcp add --scope project screen-capture -- <ビルド成果物の絶対パス>
# Claude Code セッション内で /mcp から承認・接続
swift test   # 単体・統合テスト
```
