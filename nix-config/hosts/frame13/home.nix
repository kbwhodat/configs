{ ... }:

# Only what differs from roles/nixos/home.nix.
{
  # AMD laptop: no nvidia library path, no docking rules, no gaming clients.
  modules.linux.desktopExtras.enable = false;
  modules.gaming.enable = false;

  home.sessionVariables = {
    GPUI_X11_SCALE_FACTOR = "1"; # This prevent zed from trying calculate the dpi of my system
    MOZ_DISABLE_RDD_SANDBOX = "1";
    MOZ_ACCELERATED = "false";
    MOZ_WEBRENDER = "0";
    LIBGL_ALWAYS_SOFTWARE = "1";
  };
}
