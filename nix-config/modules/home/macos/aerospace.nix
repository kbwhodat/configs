{ pkgs, inputs, ... }:
let
  unstable = import inputs.unstable {
    system = pkgs.stdenv.hostPlatform.system;
    config = pkgs.config;
  };
in
{
  programs.aerospace = {
    enable = true;
    # stable (26.05) carries 0.20.3; unstable has the current 0.21.x.
    package = unstable.aerospace;
    launchd.enable = true;
    # Config lives at ~/.config/aerospace/aerospace.toml, edited directly
    # (same pattern Hammerspoon uses).  We deliberately do NOT set
    # `settings = ...` here, because the home-manager module would then
    # write ~/.aerospace.toml — AeroSpace would discover both files and
    # error "ambiguous config".  By leaving `settings` unset, only the
    # ~/.config/aerospace/aerospace.toml file exists and is authoritative.
  };
}
