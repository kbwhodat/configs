{ pkgs, lib, ... }:
{
  # Intel Mac gets stable nixpkgs in place of unstable (lib/default.nix),
  # and stable carries AeroSpace 0.20.3.  AeroSpace ships as a prebuilt
  # universal binary, so pin the current release directly.
  programs.aerospace.package = lib.mkForce (pkgs.aerospace.overrideAttrs (_: rec {
    version = "0.21.3-Beta";
    src = pkgs.fetchzip {
      url = "https://github.com/nikitabobko/AeroSpace/releases/download/v${version}/AeroSpace-v${version}.zip";
      hash = "sha256-JHXtF3IKUbge7z2cMBi4L9IruiByNPCIKugLe4ymvys=";
    };
  }));

  # Intel Mac: these have no x86_64-darwin build in the pinned inputs.
  modules.ai.opencode.enable = false;
  modules.ai.mcp-servers.enable = false;
}
