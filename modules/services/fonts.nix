# Default font set, including the Nerd Font used by the bar and terminal.
_: {
  flake.modules.nixos.fonts = { pkgs, ... }: {
    fonts.packages = with pkgs; [
      nerd-fonts.jetbrains-mono
      noto-fonts
      noto-fonts-cjk-sans
      noto-fonts-color-emoji
    ];
    fonts.fontconfig.defaultFonts.monospace = [ "JetBrainsMono Nerd Font" ];
  };
}
