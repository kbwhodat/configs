{ lib, ... }:
{
  # Intel Mac: the role's Homebrew lists minus what this machine does not
  # get (container is Apple-silicon only; flutter, karabiner-elements,
  # freetube and gcloud-cli, with its python@3.14 dependency, are dropped).
  # mkForce replaces the role's lists instead of appending to them.
  homebrew.brews = lib.mkForce [ ];
  homebrew.casks = lib.mkForce [ "crmne/tap/spotifast" "mitmproxy" "tuna" "sublime-text" "google-chrome" "hammerspoon" "helium-browser" ];
  # ^ helium-browser: the NUR package (modules/home/browsers/helium.nix)
  # has no x86_64-darwin source, but upstream ships an Intel build that
  # the Homebrew cask installs.

  # Old Intel GPU: skip the blur behind windows, menus and the Dock.
  system.defaults.universalaccess.reduceTransparency = true;
}
