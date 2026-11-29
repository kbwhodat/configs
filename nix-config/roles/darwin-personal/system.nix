{
    pkgs,
    inputs,
    config,
    lib,
    ...
}: 

let
  ompLibPath = lib.makeLibraryPath [ pkgs.llvmPackages.openmp ];

in
{
  imports = [ ../../modules/system/nextdns-lockdown ];

# nix configuration
# reference: https://daiderd.com/nix-darwin/manual/index.html#sec-options

  system.primaryUser = "katob";

  nix.enable = false;

  # lima 1.2.2 is EOL/insecure but still in nixpkgs; allow it explicitly.
  # Bump or remove once lima is upgraded upstream.
  nixpkgs.config.permittedInsecurePackages = [
    "lima-full-1.2.2"
    "lima-additional-guestagents-1.2.2"
    "lima-1.2.2"
  ];

  #services.nix-daemon.enable = true; # auto upgrade nix package and daemon service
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
        # Menu bar VISIBLE (explicit false, not unset: a brief
        # hide-the-menu-bar experiment wrote `true' to the macOS
        # defaults, and nix-darwin doesn't clean up removed options —
        # only an explicit false flips it back).  Verdict from the
        # experiment: the focused-app name in the bar is wanted.
        NSGlobalDomain._HIHideMenuBar = false;
        menuExtraClock.Show24Hour = true;
        # Disable press-and-hold accent menu for Sublime Text (enable key repeat)
        CustomUserPreferences."com.sublimetext.4".ApplePressAndHoldEnabled = false;
        # Disable macOS screenshot shortcuts (Cmd+Shift+3/4) - used by Aerospace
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
        # Block redlib settings/search/user pages and kagi settings in Chromium-based browsers
        CustomUserPreferences."org.chromium.Thorium" = {
          # uBlock Origin managed filters: block kagi's hamburger-menu
          # settings API (URLBlocklist only covers page navigations).
          "3rdparty".extensions."blockjmkbacgjkknlgpkjjiijinjdanf".toOverwrite.filters = [
            "||kagi.com/api/quick_settings^"
          ];
          URLBlocklist = [
            # Chromium URLBlocklist: path is a prefix, no wildcards.
            "https://redlib.catsarch.com/settings"
            "https://redlib.catsarch.com/search"
            "https://redlib.catsarch.com/r/?q=*"   # per-subreddit search
            "https://redlib.catsarch.com/u/"
            "https://redlib.catsarch.com/user/"
            "https://kagi.com/settings"
            "https://kagi.com/images"
            "https://kagi.com/videos"
          ];
        };
        CustomUserPreferences."org.chromium.Chromium" = {
          URLBlocklist = [
            # Chromium URLBlocklist: path is a prefix, no wildcards.
            "https://redlib.catsarch.com/settings"
            "https://redlib.catsarch.com/search"
            "https://redlib.catsarch.com/r/?q=*"   # per-subreddit search
            "https://redlib.catsarch.com/u/"
            "https://redlib.catsarch.com/user/"
            "https://kagi.com/settings"
            "https://kagi.com/images"
            "https://kagi.com/videos"
          ];
        };
        CustomUserPreferences."com.google.Chrome" = {
          URLBlocklist = [
            # Chromium URLBlocklist: path is a prefix, no wildcards.
            "https://redlib.catsarch.com/settings"
            "https://redlib.catsarch.com/search"
            "https://redlib.catsarch.com/r/?q=*"   # per-subreddit search
            "https://redlib.catsarch.com/u/"
            "https://redlib.catsarch.com/user/"
            "https://kagi.com/settings"
            "https://kagi.com/images"
            "https://kagi.com/videos"
          ];
        };
      };
    };

  security.pam.services.sudo_local.touchIdAuth = true;

  nix.extraOptions = ''
    experimental-features = nix-command flakes
  '';

  services.postgresql = {
    enable = if config.networking.hostName == "nixos-server" then true else false;
  };

  environment.systemPackages = with pkgs; [ 
    pinentry_mac
    # yabai
    docker-client
    # skhd
    iina
    colima
    lima
    darwin.libiconv
    cocoapods
    lightgbm
    llvmPackages.openmp
    maturin
    (if config.networking.hostName == "macos-mini" then postgresql else postgresql)
  ];

  environment.variables = {
    DYLD_LIBRARY_PATH = ompLibPath;
  };

  launchd.user.agents.docker = {
    serviceConfig.ProgramArguments = [ "/Users/katob/.config/nix-config/scripts/start_colima.sh" ];
    serviceConfig.RunAtLoad = false;
    serviceConfig.KeepAlive = false;
    serviceConfig.StandardOutPath = "/tmp/colima.out";
    serviceConfig.StandardErrorPath = "/tmp/colima.err";
  };

#  launchd.user.agents.ollama = {
#    serviceConfig.ProgramArguments = [ "${pkgs.ollama}/bin/ollama" "serve" ];
#    serviceConfig.KeepAlive = true;
#    serviceConfig.RunAtLoad = true;
#  };

  services.yabai.enable = false;
  services.yabai.enableScriptingAddition = false;
  services.skhd.enable = false;
  services.lorri.enable = false;

  users.users.katob.openssh.authorizedKeys.keys = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBg9pgGGGQebQRNWGf13JgnAMhai5K0n7MUbk52iU11W katob@macos-mini"
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEYQ8ND6g0vadPcOG0M0X5PbrNIf8xvNmwL59kX6HAYj iphone-termius@katob 2026-05-12"
  ];

  services.openssh = {
    enable = true;
    extraConfig = ''
      PasswordAuthentication no
      KbdInteractiveAuthentication no
      PermitRootLogin no
    '';
  };

  services.tailscale.enable = true;

  nixpkgs.config.allowUnfree = true;
  nixpkgs.config.allowBroken = true;
  nixpkgs.config.allowUnsupportedSystem = true; 

  # NextDNS lockdown: pinned Wi-Fi DNS + PF port-53 block; generates
  # /etc/web-filter.mobileconfig (install once manually).
  modules.nextdnsLockdown.enable = true;

  services.nextdns = {
    enable = false;
    arguments = [
      "-config"
      "66f183"
    ];
  };

  fonts.packages = with pkgs; [
    pkgs.nerd-fonts.roboto-mono
    pkgs.nerd-fonts.comic-shanns-mono
    pkgs.nerd-fonts.symbols-only
    nerd-fonts.commit-mono
  ];

  homebrew = {
    enable = true;
    onActivation.upgrade = true;
    onActivation.autoUpdate = true;
    onActivation.cleanup = "zap";
    onActivation.extraFlags = [ "--force" ];

    taps = ["FelixKratz/formulae" "nikitabobko/tap" "crmne/tap"];
    # python@3.14: the gcloud-cli cask depends on it, but `cleanup = "zap"`
    # still removes it (and then aborts activation on its deps) unless listed.
    brews = [ "container" "chawan" "python@3.14" ];
    casks = [ "crmne/tap/spotifast" "mitmproxy" "tuna" "sublime-text" "flutter" "karabiner-elements" "google-chrome" "freetube" "hammerspoon" "gcloud-cli"];
  };

  nix.settings = {
    download-buffer-size = 524288000;
    allowed-users = ["root" "katob"];
    trusted-users = ["root" "katob"];
    
    # Performance optimizations
    max-jobs = "auto";
    cores = 0;
    http-connections = 50;
    max-substitution-jobs = 16;
    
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
