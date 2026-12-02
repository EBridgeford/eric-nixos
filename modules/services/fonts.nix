# Font packages. stylix sets fonts.fontconfig.defaultFonts (monospace/sans-serif/
# serif/emoji) and pulls in the same packages, so they are not repeated here;
# this aspect only adds the CJK fallback.
_: {
  flake.modules.nixos.fonts = { pkgs, ... }: {
    fonts.packages = with pkgs; [
      nerd-fonts.jetbrains-mono
      noto-fonts
      noto-fonts-cjk-sans
      noto-fonts-color-emoji
    ];
  };
}
