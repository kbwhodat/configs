{
    pkgs,
    inputs,
    config,
    ...
}:

{
  system.primaryUser = "katob";

  nix.enable = true; # auto upgrade nix package and daemon service

  # lima 1.2.2 is EOL/insecure but still in nixpkgs; allow it explicitly.
  # Bump or remove once lima is upgraded upstream.
  nixpkgs.config.permittedInsecurePackages = [
    "lima-full-1.2.2"
    "lima-additional-guestagents-1.2.2"
    "lima-1.2.2"
  ];
    system = {
      defaults = {
        NSGlobalDomain.AppleICUForce24HourTime = true;

        # AeroSpace: recommended by its guide.  One desktop across all
        # monitors ("Displays have separate Spaces" OFF) keeps its
        # off-screen hidden windows from bleeding onto another screen;
        # needs a logout to apply.  Grouping keeps Mission Control
        # thumbnails a usable size.
        spaces.spans-displays = true;
        dock.expose-group-apps = true;
        menuExtraClock.Show24Hour = true;
        # Disable press-and-hold accent menu for Sublime Text (enable key repeat)
        CustomUserPreferences."com.sublimetext.4".ApplePressAndHoldEnabled = false;
        # Disable macOS screenshot shortcuts (Cmd+Shift+3/4/5) - used by Aerospace
        # Disable Spotlight shortcut (Cmd+Space) - used by Raycast
        CustomUserPreferences."com.apple.symbolichotkeys" = {
          AppleSymbolicHotKeys = {
            "28" = { enabled = false; };  # Cmd+Shift+3 screenshot to file
            "29" = { enabled = false; };  # Cmd+Ctrl+Shift+3 screenshot to clipboard
            "30" = { enabled = false; };  # Cmd+Shift+4 selection to file
            "31" = { enabled = false; };  # Cmd+Ctrl+Shift+4 selection to clipboard
            "64" = { enabled = false; };  # Cmd+Space Spotlight search
            "65" = { enabled = false; };  # Cmd+Option+Space Finder search
            "184" = { enabled = false; }; # Cmd+Shift+5 screenshot/recording options
          };
        };
      };
    };

  security.pam.services.sudo_local.touchIdAuth = true;

  # ids.uids.nixbld = 301;
  nix.extraOptions = ''
    experimental-features = nix-command flakes
  '';

  environment.systemPackages = with pkgs; [
    pinentry_mac
    # yabai
    docker-client
    # skhd
    iina
    colima
    lima
    darwin.libiconv
    python313
  ];

  launchd.user.agents.docker = {
    serviceConfig.ProgramArguments = [ "/Users/katob/.config/nix-config/scripts/start_colima.sh" ];
    serviceConfig.RunAtLoad = false;
    serviceConfig.KeepAlive = false;
    serviceConfig.StandardOutPath = "/tmp/colima.out";
    serviceConfig.StandardErrorPath = "/tmp/colima.err";
  };

  services.yabai.enable = false;
  services.yabai.enableScriptingAddition = true;
  services.skhd.enable = false;
  services.lorri.enable = false;

  nixpkgs.config.allowUnfree = true;
  nixpkgs.config.allowBroken = true;
  nixpkgs.config.allowUnsupportedSystem = true;

  fonts.packages = with pkgs; [
    pkgs.nerd-fonts.roboto-mono
    pkgs.nerd-fonts.comic-shanns-mono
    pkgs.nerd-fonts.symbols-only
    nerd-fonts.commit-mono
  ];

  homebrew = {
    # enable = true;
    # onActivation.upgrade = true;
    # onActivation.autoUpdate = true;
    onActivation.cleanup = "zap";

    taps = ["homebrew/services" "FelixKratz/formulae" "nikitabobko/tap"];
    brews = [ "colima" "terragrunt" "helm" "kubectl" "chawan"];
    casks = [ "sublime-text" "freetube" "mitmproxy" "karabiner-elements" "clocker" "zed" "dbeaver-community" "hammerspoon" "raycast" "ungoogled-chromium" "gcloud-cli"];
  };

  nix.settings = {
    download-buffer-size = 524288000;
    ssl-cert-file = "/etc/nix/ca-bundle.pem";
    allowed-users = ["root" "katob"];
    trusted-users = ["root" "katob"];
    
    # Performance optimizations
    max-jobs = "auto";                    # Parallel build jobs (already set)
    cores = 0;                            # Use all cores per job (0 = auto)
    http-connections = 50;                # More parallel downloads (default is 25)
    max-substitution-jobs = 16;           # More parallel binary cache fetches
    
    # Additional caches for faster binary fetches
    substituters = [
      "https://cache.nixos.org"
      "https://nix-community.cachix.org"
      "https://chawan-nix-flake.cachix.org"
    ];
    trusted-public-keys = [
      "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "chawan-nix-flake.cachix.org-1:guW77ag6Q9K4NVJ3gh5H4jsT4QlKfYAVooSFbDXAxD4="
    ];
  };

  # Increase system-wide file descriptor and process limits
  launchd.daemons.limit-maxfiles = {
    serviceConfig = {
      Label = "org.nixos.limit-maxfiles";
      ProgramArguments = [
        "launchctl"
        "limit"
        "maxfiles"
        "524288"
        "524288"
      ];
      RunAtLoad = true;
    };
  };

  launchd.daemons.limit-maxproc = {
    serviceConfig = {
      Label = "org.nixos.limit-maxproc";
      ProgramArguments = [
        "launchctl"
        "limit"
        "maxproc"
        "2048"
        "2048"
      ];
      RunAtLoad = true;
    };
  };

  system.stateVersion = 4;
}
