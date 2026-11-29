{ lib, config, pkgs, ... }:

let
  # Define the library path here
  libraryPath = lib.makeLibraryPath [
    pkgs.glibc
  ];

  ldLibraryPath = lib.makeLibraryPath [
    pkgs.gcc_multi
    pkgs.linuxPackages.nvidia_x11
    pkgs.glibc
    pkgs.glib
    pkgs.nss_latest
    pkgs.xorg.libxcb
    pkgs.nspr
    # pkgs.mesa
    pkgs.libGL
    pkgs.stdenv.cc.cc.lib
    pkgs.zlib
  ];
  cfg = config.modules.linux.desktopExtras;
in
{
  # Everything the desktop boxes (main, server, util) get that frame13
  # opts out of: display-docking rules, the nvidia/glibc library path,
  # and a few extra desktop apps.
  options.modules.linux.desktopExtras.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "grobi docking rules, nvidia LD_LIBRARY_PATH, extra desktop apps (off on frame13)";
  };

  config = lib.mkIf cfg.enable {
    services.grobi = {
      enable = true;
      rules = [
        {
          name = "server";
          outputs_connected = [ "HDMI-2" ];
          outputs_present = [ "HDMI-2" ];
          primary = true;
          atomic = true;
        }
        {
          name = "docked";
          outputs_connected = [ "DVI-I-2-2" "DVI-I-1-1" ];
          atomic = true;
          configure_row = [ "DVI-I-2-2" "DVI-I-1-1" ];
          primary = "DVI-I-2-2";
          # execute_after = [
          #   "${pkgs.nitrogen}/bin/nitrogen --restore"
          #   "${pkgs.qtile}/bin/qtile cmd-obj -o cmd -f restart"
          #   "${pkgs.networkmanager}/bin/nmcli radio wifi off"
          # ];
        }
        {
          name = "undocked";
          outputs_disconnected = [ "DVI-I-2-2" "DVI-I-1-1" ];
          configure_single = "eDP-1";
          primary = true;
          atomic = true;
          # execute_after = [
          #   "${pkgs.nitrogen}/bin/nitrogen --restore"
          #   "${pkgs.qtile}/bin/qtile cmd-obj -o cmd -f restart"
          #   "${pkgs.networkmanager}/bin/nmcli radio wifi on"
          # ];
        }
        {
          name = "fallback";
          configure_single = "eDP-1";
        }
      ];
    };

    home.packages = with pkgs; [
      keepassxc
      obsidian
      maven
      autorandr
      clang
      transmission_4-qt
      bluez
    ];

    home.sessionVariables = {
      LD_LIBRARY_PATH = "${pkgs.lib.optionalString (builtins.getEnv "LD_LIBRARY_PATH" != "") (builtins.getEnv "LD_LIBRARY_PATH" + ":")}${ldLibraryPath}";
      LIBRARY_PATH = "${pkgs.lib.optionalString (builtins.getEnv "LIBRARY_PATH" != "") (builtins.getEnv "LIBRARY_PATH" + ":")}${libraryPath}";
    };
  };
}
