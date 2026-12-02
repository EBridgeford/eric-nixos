# Font packages. stylix (modules/desktop/stylix.nix) sets
# fonts.fontconfig.defaultFonts and installs the fonts it references
# (JetBrains Mono Nerd Font, Noto Sans, Noto Color Emoji), so this aspect only
# adds the CJK fallback those do not cover.
_: {
  flake.modules.nixos.fonts = { pkgs, ... }: {
    fonts.packages = with pkgs; [
      noto-fonts-cjk-sans
    ];
  };
}
