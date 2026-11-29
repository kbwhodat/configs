{ inputs, pkgs, config, lib, ... }:
let cfg = config.modules.shell; in {
  options.modules.shell.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Shells and multiplexer (zsh, bash, tmux, direnv)";
  };

  imports = [
    ./bash.nix
    ./zsh.nix
    ./direnv.nix
    ./tmux.nix
  ];

  config = lib.mkIf cfg.enable {
    home.sessionVariables = {
      BROWSER = "zen";
      TERMINAL = "wezterm";
    };

    home.shellAliases = {};
  };
}
