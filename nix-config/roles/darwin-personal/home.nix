{ inputs, config, lib, pkgs, ... }:

{
	imports = [
    ../../modules/home/sops
    ../../modules/home/shell
    ../../modules/home/terminals
    ../../modules/home/dev
    ../../modules/home/apps
    ../../modules/home/vms
    ../../modules/home/packages
    ../../modules/home/browsers
    ../../modules/home/keyboard
    ../../modules/home/editors
    ../../modules/home/lsp
    ../../modules/home/personal
    ../../modules/home/macos
    ../../modules/home/ai
	];

  # Home Manager needs a bit of information about you and the paths it should
  # manage.
  home.username = "katob";
  home.homeDirectory = "/Users/katob";
  manual.html.enable = false;
  manual.manpages.enable = false;
  manual.json.enable = false;
  home.enableNixpkgsReleaseCheck = false;

  home.stateVersion = "25.11"; # Please read the comment before changing.

  #home.file."/Users/katob/.katotoken".source = config.sops.secrets."github-token".path;
  home.sessionVariables = {
    # EDITOR = "nvim";
  };

  # programs = {
  #   direnv = {
  #     enable = true;
  #     enableBashIntegration = true; # see note on other shells below
  #       nix-direnv.enable = true;
  #   };
  #
  #   bash.enable = true; # see note on other shells below
  # };

  programs.firefox.enable = lib.mkForce false;
  programs.home-manager.enable = true;

  targets.darwin.copyApps.enable = true;
  targets.darwin.copyApps.enableChecks = false;

  home.activation.cleanupHomeManagerApps = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    # Cleanup old malformed Home Manager Apps entry created from DMG convenience
    # symlink named as a single space (" ") that points to /Applications.
    hm_apps="$HOME/Applications/Home Manager Apps"
    if [ -e "$hm_apps/ " ]; then
      rm -rf "$hm_apps/ "
    fi
  '';
}
