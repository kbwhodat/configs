{ inputs, config, pkgs, ... }:

{
	imports = [
    # ../../modules/home/sops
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
    ../../modules/home/macos
    ../../modules/home/work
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

  programs = {
    direnv = {
      enable = true;
      enableBashIntegration = true; # see note on other shells below
        nix-direnv.enable = true;
    };

    bash.enable = true; # see note on other shells below
  };

  programs.home-manager.enable = true;

  # ===================================================================
  # WORK-LAPTOP ISOLATION POLICY (mac-work)
  # ===================================================================
  # The work blueprint imports the same topic umbrellas as personal
  # hosts, and umbrellas default-enable their members — so anything NOT
  # explicitly disabled here lands on the corporate laptop.  This file
  # is the single place that says what work does NOT get.
  #
  # Sanctioned on work: claude-code (nix-managed settings/skills;
  # binary via brew), firefox from nix; Edge/Helium are corp/brew
  # managed, outside nix.

  # --- AI: claude-code + rtk ONLY --------------------------------
  modules.ai.claude-code.enable            = true;
  modules.ai.rtk.enable                    = true;   # sanctioned for work
  modules.ai.opencode.enable               = false;
  modules.ai.kimi-cli.enable               = false;
  modules.ai.mcp-servers.enable            = false;
  modules.ai.jobdrop.enable                = false;  # job scraper — NEVER on work

  # --- Browsers: firefox only from nix ---------------------------
  modules.browsers.zen.enable = false;   # re-signed bundle — endpoint-security bait

  # --- Personal tools --------------------------------------------
  modules.apps.bookokrat.enable         = false;
  modules.macos.annotate.enable         = false;  # unvetted third-party binary
  modules.editors.claude-acp.enable     = false;  # npm-fetched; Zscaler blocks npm at work
  modules.packages.personalTools.enable = false;  # nmap/newsboat/taskwarrior
}
