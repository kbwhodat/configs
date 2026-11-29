{ config, lib, ... }: {
  options.modules.terminals.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Terminal emulators (wezterm, kitty, alacritty, rio)";
  };

  imports = [
    ./kitty.nix
    ./rio.nix
    ./wezterm.nix
    ./alacritty.nix
    # ./ghostty.nix
    # ./ghostty-hm.nix
  ];
}
