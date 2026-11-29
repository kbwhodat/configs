{ config, lib, pkgs, ... }:
let cfg = config.modules.macos.annotate; in {
  options.modules.macos.annotate.enable = lib.mkEnableOption "Annotate (draw on screen)";

  config = lib.mkIf cfg.enable {
    home.packages = [ pkgs.annotate ];

    # Annotate has no config file; its Settings window writes these macOS
    # preferences.  Only non-default values are stored.  To change one,
    # set it in the app, then `defaults read com.epilande.Annotate`.
    targets.darwin.defaults."com.epilande.Annotate" = {
      DefaultTool = "pen";
      ActiveCursorStyle = "none";
      EnableBoard = false;
      FadeMode = false;   # drawings persist; Space in the overlay toggles fading
      HideToolFeedback = true;
      ToolbarVisible = false;
      ToolbarShowsShortcuts = false;
      # Carbon key codes: 0 = A, 6 = Z; modifiers 6400 = Control+Option+Command.
      # Never typed by hand: Hammerspoon sends them for Caps+Space / Caps+Z
      # (~/.config/hammerspoon/init.lua).
      KeyboardShortcuts_toggleOverlay = ''{"carbonKeyCode":0,"carbonModifiers":6400}'';
      KeyboardShortcuts_toggleAlwaysOnMode = ''{"carbonKeyCode":6,"carbonModifiers":6400}'';
      # In-overlay shortcuts (a bare string is a key with no modifiers).
      "shortcut.clearAll" = "q";                  # default: Option+Delete
      "shortcut.toggleBackgroundDimming" = "d";   # default: unset
    };

    # The pen colour (system orange) is an archived NSColor, which is binary
    # and so cannot go in the attrset above.  The blob was captured with
    # `plutil -extract SelectedColor raw` after picking the colour in the app.
    home.activation.annotateSelectedColor = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run /usr/bin/defaults write com.epilande.Annotate SelectedColor -data \
        "$(/usr/bin/xxd -p ${./annotate-selected-color.bin} | /usr/bin/tr -d '\n')"
    '';
  };
}
