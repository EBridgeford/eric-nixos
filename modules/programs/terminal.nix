{
  flake.modules.homeManager.terminal =
    { lib, pkgs, ... }:
    let
      # pkgs.ghostty is Linux-only; on macOS the cask-equivalent is ghostty-bin
      # (the .app), which replaces the old Homebrew cask.
      isDarwin = pkgs.stdenv.hostPlatform.isDarwin;
    in
    {
      programs.ghostty = {
        enable = true;
        package = if isDarwin then pkgs.ghostty-bin else pkgs.ghostty;
        enableBashIntegration = true;
        settings = {
          # Colors, font-family and font-size come from the stylix target.
          window-padding-x = 8;
          window-padding-y = 8;
          confirm-close-surface = false;
        }
        # window-decoration = false kills native tabs/fullscreen on macOS.
        // lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
          window-decoration = false;
          # Hyprland's SUPER+V sends Shift+Insert to the focused window (global
          # paste). Ghostty's default for Shift+Insert pastes the PRIMARY
          # selection, so point it at the clipboard instead. (SUPER+C sends
          # Ctrl+Insert, which Ghostty already maps to copy_to_clipboard.)
          keybind = [ "shift+insert=paste_from_clipboard" ];
        }
        # Make Alt behave like the Linux keybinds (Alt+h/j/k/l etc).
        // lib.optionalAttrs isDarwin {
          macos-option-as-alt = true;
        };
      };
    };
}
