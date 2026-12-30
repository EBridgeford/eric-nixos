# Placeholder until the wallpapers piece lands: a directory of PNGs drawn from the stylix palette.
{ nixos-artwork, linkFarm, ... }:
linkFarm "calm-wallpapers" [
  {
    name = "dusk.png";
    path = nixos-artwork.wallpapers.nineish-dark-gray.gnomeFilePath;
  }
]
