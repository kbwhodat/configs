{ config, pkgs, ... }: {

	home.packages = with pkgs; [
		neovim
    # runtime dependencies (image support, pkg-config)
    pkg-config
    imagemagick
    imagemagick.dev
  ];
}
