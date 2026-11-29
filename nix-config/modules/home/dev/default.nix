{ config, lib, ... }: {
  options.modules.dev.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Development tooling (jujutsu, repo checkouts, gpg, node, flutter)";
  };

  imports = [
    ./jujutsu.nix
    ./repos.nix
    ./gpg.nix
    ./flutter.nix
    ./node.nix
    # ./python.nix
    # ./ssh.nix
  ];
}
