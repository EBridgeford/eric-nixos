# Three calm ridgeline wallpapers, drawn at build time from the stylix palette.
{
  colors,
  lib,
  python3,
  runCommand,
  writeText,
}:
let
  slots = map (i: "base0${i}") (lib.stringToCharacters "0123456789ABCDEF");
  palette = writeText "wallpaper-colors.json" (builtins.toJSON (lib.getAttrs slots colors));
  drawer = python3.withPackages (ps: [
    ps.numpy
    ps.pillow
  ]);
in
runCommand "calm-wallpapers" { } ''
  ${drawer}/bin/python3 -I ${./wallpapers.py} ${palette} $out
''
