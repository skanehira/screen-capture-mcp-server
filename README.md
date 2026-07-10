# screen-capture-mcp-server

A macOS-only MCP server (stdio transport) that lets a Claude Code session capture the currently
selected window or display and send it back as image content, so you can show your screen inline
in a conversation instead of pasting screenshots manually. It ships as a single bare executable (no
`.app` bundle).

## Requirements

- macOS 15.2+ (Sequoia). Target display names rely on
  `SCContentFilter.includedWindows`/`includedDisplays`, which are only available there.
- Swift 6 toolchain (Xcode 16+).

## Build

```sh
swift build -c release
```

The binary is produced at `.build/release/ScreenCaptureMCP`.

## Install as an MCP server

Register the built binary with Claude Code:

```sh
claude mcp add --scope project screen-capture -- <absolute-path-to-binary>
```

Then approve the connection from `/mcp` inside a Claude Code session.

### Via Nix

If you manage packages with Nix, build the published release binary directly with:

```sh
nix build github:skanehira/screen-capture-mcp-server
```

The binary is produced at `result/bin/ScreenCaptureMCP`. To consume it as an overlay in another
flake (e.g. Home Manager), add this repo as a flake input and apply `overlays.default`, which
exposes `pkgs.screen-capture-mcp-server`.

## Usage

Interaction happens through the `capture` skill (`.claude/skills/capture/SKILL.md`), which maps
slash-command arguments to the server's MCP tools:

| Command             | MCP tool        | Behavior                                                                                                                           |
| ------------------- | --------------- | ---------------------------------------------------------------------------------------------------------------------------------- |
| `/capture switch`   | `select_target` | Show the native window/display picker and set the selection as the current capture target.                                         |
| `/capture <prompt>` | `capture`       | Capture the current target (auto-selecting one via the picker if none is selected) and answer `<prompt>` using the returned image. |
| `/capture exit`     | `end_capture`   | Clear the current selection and dismiss the overlay.                                                                               |

While a target is selected, a border overlay is drawn around it; the overlay is hidden right
before each capture (so it doesn't appear in the screenshot) and re-shown afterward.

## Architecture

Clean Architecture with a one-way dependency flow (unstable/external → stable/domain):

| Layer          | Responsibility                                                             | Path                                       |
| -------------- | -------------------------------------------------------------------------- | ------------------------------------------ |
| MCP Server     | Receives `tools/call` over stdio, delegates to Application                 | `Sources/ScreenCaptureMCP/MCPServer/`      |
| Application    | Orchestrates use cases (calls Infrastructure ports, mutates Domain state)  | `Sources/ScreenCaptureMCP/Application/`    |
| Domain         | Pure state/logic with no I/O (`SelectionState` transitions, value objects) | `Sources/ScreenCaptureMCP/Domain/`         |
| Infrastructure | Adapters implementing Domain-defined ports over ScreenCaptureKit/AppKit    | `Sources/ScreenCaptureMCP/Infrastructure/` |

See `CLAUDE.md` and `docs/DESIGN.md`/`docs/DESIGN_DETAIL.md` for the full design trail (user
stories, use cases, domain model, and design decisions).

## Development

```sh
swift build                                                    # debug build
swift test                                                      # run all tests
swift test --filter CaptureUseCaseTests                         # run one test target/class
swift test --filter CaptureUseCaseTests/testCaptureSucceeds     # run one test method
swift format lint --recursive --strict Sources Tests            # lint
swift format format --recursive --in-place Sources Tests        # format
```

Automated tests cannot drive the native picker, screen recording, or WindowServer overlay
rendering (they require human clicks). These are verified manually by registering the built
binary as described above and running `/capture switch`, `/capture <prompt>`, `/capture exit` from
a real Claude Code session.

## CI

GitHub Actions (`.github/workflows/`) runs on every push to `main` and all pull requests:

- **lint** — `swift format lint`
- **format** — `swift format format` (fails if it would change any file)
- **build** — `swift build` + `swift test`

Pushing a `v*.*.*` tag builds a release binary (`swift build -c release`) and publishes it as a
GitHub Release asset.
