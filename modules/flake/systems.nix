{ inputs, ... }:
{
  # Darwin is listed so `nix fmt` and the devShell work on the Mac.
  systems = [
    "x86_64-linux"
    "aarch64-darwin"
  ];

  imports = [ inputs.flake-parts.flakeModules.modules ];
}
