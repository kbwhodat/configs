{ lib, config, pkgs, ... }:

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
    ../../modules/home/ai
    ../../modules/home/gaming
    ../../modules/home/linux
	];

  home.username = "katob";
  home.homeDirectory = "/home/katob";

  home.stateVersion = "25.11"; # Please read the comment before changing.

  home.packages = with pkgs; [
    alsa-utils
    xorg.xorgserver
    vulkan-tools
		nmap
    pciutils
    xclip
    xsel
    xdotool
    ueberzug
    pulseaudio
    yaegi # go interpreter
    dunst
    clang-tools
  ];

  
  home.enableNixpkgsReleaseCheck = false;

  programs.home-manager.enable = true;

  xdg.enable = true;
  xdg.userDirs.enable = true;

  # services.pass-secret-service = {
  #   enable = true;
  #   package = pkgs.libsecret;
  # };
}
