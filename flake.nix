{
  description = "screen-capture-mcp-server (macOS screen capture MCP server) binary.";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs =
    { self, nixpkgs }:
    let
      systems = [ "aarch64-darwin" ]; # release バイナリは GH Actions macos-15 (arm64) ビルドのみ
      forAllSystems = nixpkgs.lib.genAttrs systems;
    in
    {
      packages = forAllSystems (
        system:
        let
          pkgs = import nixpkgs { inherit system; };
        in
        {
          screen-capture-mcp-server = pkgs.callPackage ./package.nix { };
          default = self.packages.${system}.screen-capture-mcp-server;
        }
      );

      overlays.default =
        _final: prev:
        nixpkgs.lib.optionalAttrs prev.stdenv.hostPlatform.isDarwin {
          screen-capture-mcp-server = self.packages.${prev.stdenv.hostPlatform.system}.default;
        };
    };
}
