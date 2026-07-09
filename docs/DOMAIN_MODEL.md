# ドメインモデル

## 集約

このドメインは単一プロセス内の1つの集約のみで構成される。

- **集約ルート**: `SelectionState`（選択状態）
- **境界**: 「今どのキャプチャ対象が選ばれているか」という整合性はサーバープロセス内で常に単一である必要があり、`SelectionState` が一括で管理する。永続化はせず、プロセスのメモリ上にのみ存在する

## クラス図

```mermaid
classDiagram
    class SelectionState {
        <<Aggregate Root, Entity>>
        +CaptureTarget? currentTarget
        +select(target: CaptureTarget) void
        +clear() void
        +isSelected() Bool
    }

    class CaptureTarget {
        <<Value Object>>
        +String osIdentifier
        +TargetKind kind
        +String displayName
    }

    class TargetKind {
        <<Value Object, Enum>>
        window
        display
    }

    class Capture {
        <<Value Object>>
        +Data imageData
        +String mimeType
        +Date takenAt
    }

    class ContentPicker {
        <<Domain Service>>
        +present() CaptureTarget?
    }

    class SelectionOverlay {
        <<Domain Service>>
        +show(target: CaptureTarget) void
        +hide() void
        +dismiss() void
    }

    class PermissionGuidance {
        <<Value Object>>
        +String message
    }

    SelectionState "1" o-- "0..1" CaptureTarget : currentTarget
    CaptureTarget "1" -- "1" TargetKind : kind
    ContentPicker ..> CaptureTarget : returns
    SelectionOverlay ..> SelectionState : observes
    Capture ..> CaptureTarget : capturedFrom
```

## ドメインイベント

| イベント                  | 発生条件                                                       | 結果                                                                                                                                  |
| ------------------------- | -------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------- |
| `TargetSelected`          | ピッカーでユーザーが対象を確定した                             | `SelectionState.currentTarget` が更新され、`SelectionOverlay` が新しい対象へ移動する                                                  |
| `SelectionCancelled`      | ピッカーをキャンセルした                                       | `SelectionState` は変化しない（未選択なら未選択のまま、選択済みなら直前の選択を維持）                                                 |
| `TargetBecameUnavailable` | 選択中の対象（ウィンドウ）が閉じられた状態でキャプチャを試みた | `SelectionState.currentTarget` が `nil` に戻り、`ContentPicker` の自動提示（`TargetSelected` または `SelectionCancelled` へ）に繋がる |
| `CaptureCompleted`        | `Capture` の取得に成功した                                     | 画像データが MCP tool result として返る                                                                                               |
| `CaptureFailed`           | 画面録画権限不足などでキャプチャに失敗した                     | `PermissionGuidance` が返る                                                                                                           |
| `CaptureSessionEnded`     | ユーザーがキャプチャセッションの終了を要求した（`/capture exit`） | `SelectionState.currentTarget` が `nil` に戻り、`SelectionOverlay` が完全に撤去（`dismiss`）される。未選択の状態で発生しても冪等に成功する。`TargetBecameUnavailable`（対象消失によるシステム起因のクリア）とは異なり、ユーザー起因である点で区別する |

## 状態遷移（SelectionState）

```mermaid
stateDiagram-v2
    [*] --> 未選択
    未選択 --> 選択済み: TargetSelected
    選択済み --> 選択済み: TargetSelected（選び直し）
    選択済み --> 未選択: TargetBecameUnavailable
    未選択 --> 未選択: SelectionCancelled
    選択済み --> 選択済み: SelectionCancelled（維持）
    選択済み --> 未選択: CaptureSessionEnded
    未選択 --> 未選択: CaptureSessionEnded（冪等）
```

## モデリング上の判断

- **エンティティは `SelectionState` のみ**。プロセスにつき常に1つだけ存在し、時間とともに保持する対象が変わっても「同じ選択状態」という同一性を保つため
- **`CaptureTarget` と `Capture` は値オブジェクト**。前者は OS 識別子込みの属性の組み合わせで等価性を判断でき不変、後者は撮影のたびに生成される使い捨ての不変値であり、どちらも独自のライフサイクル管理は不要
- **`ContentPicker` と `SelectionOverlay` はドメインサービス**。外部システム（OS の picker UI / WindowServer）との連携そのものがドメインロジックの一部であり、特定のエンティティ・値オブジェクトの責務には収まらないため
- **永続化・履歴管理は行わない**。ユーザーストーリーの Won't 項目（動画・連続キャプチャ）とも整合し、`Capture` を保存するリポジトリは設けない
- **`ToolInvocation`（ツール呼び出し）はクラス図に含めない**。用語集には存在するが、`capture` スキル経由の MCP ツール呼び出し自体はアプリケーション層（外部からドメインを起動する入力）の概念であり、`SelectionState` 集約が内部に保持すべき状態・振る舞いではないため
