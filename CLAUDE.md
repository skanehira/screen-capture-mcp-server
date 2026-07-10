# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

A macOS-only MCP server (stdio transport) that lets a Claude Code session capture the currently
selected window/display and send it back as image content, so the user can show their screen
inline in a conversation instead of pasting screenshots manually. It ships as a single bare
executable (no `.app` bundle) and is invoked from Claude Code through the `capture` skill at
`.claude/skills/capture/SKILL.md`, which maps `/capture switch`, `/capture exit`, and
`/capture <prompt>` to the `select_target`, `end_capture`, and `capture` MCP tools respectively.

Requires macOS 15.2+ (Sequoia) because target display names rely on
`SCContentFilter.includedWindows`/`includedDisplays`, which are only available there.

## Commands

```sh
swift build              # debug build
swift build -c release   # release build
swift test                # run all tests
swift test --filter CaptureUseCaseTests                       # run one test target/class
swift test --filter CaptureUseCaseTests/testCaptureSucceeds    # run one test method
nix flake check           # validate flake.nix/package.nix
nix build .#default       # fetch the published release binary via Nix (see flake.nix/package.nix)
```

CI (`.github/workflows/ci.yml`) runs `lint` (`swift format lint`), `format` (`swift format
format` + `git diff --exit-code`), and `build-and-test` (`swift build` + `swift test`) on
`macos-15` for pushes to `main` and all PRs. `.swift-format` sets 4-space indentation and a
200-column line length to match this codebase's existing style. `.github/workflows/release.yml`
builds a release binary and publishes it as a GitHub Release asset on `v*.*.*` tag pushes.

### Manual E2E verification

Automated tests cannot drive the native picker, screen recording, or WindowServer overlay
rendering (they require human clicks). Per `docs/DESIGN.md`, these are verified manually by
registering the built binary with `claude mcp add` and running `/capture switch`,
`/capture <prompt>`, `/capture exit` from a real Claude Code session — do not attempt to automate
this with fakes beyond the existing unit/integration test suite.

## Architecture

Clean Architecture with one-way dependency flow (unstable/external → stable/domain), enforced by
an `architecture-guard` review agent. Layers, top to bottom:

| Layer | Responsibility | Path |
|---|---|---|
| MCP Server | Receives `tools/call` over stdio, delegates to Application | `Sources/ScreenCaptureMCP/MCPServer/` |
| Application | Orchestrates use cases (calls Infrastructure ports, mutates Domain state) | `Sources/ScreenCaptureMCP/Application/` |
| Domain | Pure state/logic with no I/O (`SelectionState` transitions, value objects) | `Sources/ScreenCaptureMCP/Domain/` |
| Infrastructure | Adapters implementing Domain-defined ports over ScreenCaptureKit/AppKit | `Sources/ScreenCaptureMCP/Infrastructure/` |

The three ports — `ContentPicking`, `ScreenCapturing`, `OverlayPresenting` — are protocols defined
in `Domain/` and implemented by `Infrastructure/` adapters (`ContentPickerAdapter`,
`ScreenCaptureAdapter`, `SelectionOverlayWindow`). This is the project's DI seam: all real I/O
(ScreenCaptureKit picker/capture, AppKit overlay window) goes through these ports so tests can
substitute fakes (`Tests/ScreenCaptureMCPTests/Fakes/`) instead of touching the OS.

`main.swift` is the composition root: it builds the real adapters, wires them into the three use
cases (`SelectTargetUseCase`, `CaptureUseCase`, `EndCaptureUseCase`) via `ToolHandlers`, and starts
the MCP server over stdio inside an `NSApplicationDelegate` (needed because
`SCContentSharingPicker` and the overlay `NSWindow` require an `NSApplication` run loop; the app
runs with `.accessory` activation policy so it has no Dock icon).

There is a single process-wide `SelectionState` (aggregate root, no persistence) holding at most
one `CaptureTarget` + capture handle at a time — never selected on a per-request basis. Domain
model and terminology are documented in `docs/DOMAIN_MODEL.md` and `docs/GLOSSARY.md`; consult
these before renaming or adding domain concepts, since term choices there are deliberate (e.g.
"hide" vs "dismiss" on `OverlayPresenting` are distinct lifecycle operations, not synonyms).

### Use case flow (`CaptureUseCase`, the core one)

`capture` auto-selects a target if none is currently selected, hides the overlay right before
capturing (so it doesn't appear in the screenshot), and re-shows it after. If the previously
selected target has disappeared (`targetUnavailable`), it clears state and falls back to
presenting the picker again — but only once (`allowFallback` prevents infinite fallback loops if
the freshly picked target is also immediately unavailable).

### Design docs

`docs/` contains the full requirements/design trail produced by the `requirements` skill workflow:
`USER_STORIES.md` → `USECASES.md` → `UI_SKETCH.md` → `FEASIBILITY.md` (PoC findings, e.g. picker
selection itself acts as capture consent, no separate Screen Recording permission usually needed)
→ `DOMAIN_MODEL.md` / `GLOSSARY.md` → `DESIGN.md` (architecture, tech choices, goals G1–G7) →
`DESIGN_DETAIL.md`. `TODO.md` is the phase-by-phase implementation plan consumed by the
`workflow-autopilot` skill; `docs/.autopilot/` and `docs/autopilot-reports/` are its run artifacts.
Treat `DESIGN.md`'s goals (G1–G7) as the acceptance criteria for behavioral changes to the capture
flow.
