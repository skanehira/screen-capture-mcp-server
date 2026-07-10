# GitHub Release (v*.*.*) の screen-capture-mcp-server-macos.tar.gz から
# ビルド済みバイナリを取得するだけの derivation。
# Swift/Xcode toolchain が nixpkgs に無く AppKit/ScreenCaptureKit 依存のためソースビルド不可。
#
# バージョン更新手順:
#   1. version を新しい tag (例: 0.2.0) に更新
#   2. nix store prefetch-file --json https://github.com/skanehira/screen-capture-mcp-server/releases/download/v<version>/screen-capture-mcp-server-macos.tar.gz
#   3. 出力された hash を下記 hash に反映
{
  stdenv,
  fetchurl,
  lib,
}:

stdenv.mkDerivation rec {
  pname = "screen-capture-mcp-server";
  version = "0.1.0";

  src = fetchurl {
    url = "https://github.com/skanehira/screen-capture-mcp-server/releases/download/v${version}/screen-capture-mcp-server-macos.tar.gz";
    hash = "sha256-8Mp03IfZpmD9EZDV6ooILQb7qfzuNvNu1Ukiu35TvkE=";
  };

  # tarball はディレクトリを含まずバイナリ単体を格納しているため、genericBuild の
  # 既定 unpackPhase (展開先ディレクトリへの cd を前提とする) が使えない。
  dontUnpack = true;

  installPhase = ''
    runHook preInstall
    mkdir -p $out/bin
    tar -xzf $src -C $out/bin
    chmod +x $out/bin/ScreenCaptureMCP
    ln -s ScreenCaptureMCP $out/bin/${pname}
    runHook postInstall
  '';

  meta = {
    description = "macOS screen capture MCP server for Claude Code";
    homepage = "https://github.com/skanehira/screen-capture-mcp-server";
    mainProgram = "screen-capture-mcp-server";
    platforms = [ "aarch64-darwin" ];
  };
}
