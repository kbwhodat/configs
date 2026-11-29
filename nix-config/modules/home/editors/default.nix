{ config, lib, ... }:
let cfg = config.modules.editors; in {
  options.modules.editors.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Editors bundle (emacs, zed, neovim, sublime)";
  };

  # Gate referenced from emacs.nix.  Default true = personal hosts
  # unchanged; roles/darwin-work/home.nix flips it off.
  options.modules.editors.claude-acp.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "claude-agent-acp bridge for emacs agent-shell (npm-fetched — off on work, Zscaler blocks npm)";
  };

  imports = [
    ./emacs.nix
    ./zed.nix
    ./neovim.nix
    ./sublime.nix
  ];
}
