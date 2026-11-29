{ config, lib, ... }: {
  options.modules.apps.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Standalone apps with their own config (sc-im, syncthing, bookokrat)";
  };

  # Gate for PERSONAL apps, referenced from the bare-config sub-file.
  # Default true = personal hosts unchanged; roles/darwin-work/home.nix
  # flips it off (work-laptop isolation).
  options.modules.apps.bookokrat.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "bookokrat reader + techdict (personal — off on work)";
  };

  imports = [
    ./sc-im.nix
    ./syncthing.nix
    ./bookokrat.nix
  ];
}
