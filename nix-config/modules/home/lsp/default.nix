{ pkgs, lib, config, ... }:
let cfg = config.modules.lsp; in {
  options.modules.lsp.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Language server packages";
  };

  config = lib.mkIf cfg.enable {
    home.packages = with pkgs; [
      python313Packages.jedi-language-server
      gopls
      golangci-lint
      nil
      harper
      pyright
      ruff
      ltex-ls-plus
      texlab
    ];
  };
}
