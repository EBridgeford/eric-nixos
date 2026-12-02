# disko module; _disko.nix next to a host file supplies the actual layout.
{ inputs, ... }:
{
  flake.modules.nixos.disko = {
    imports = [ inputs.disko.nixosModules.disko ];
  };
}
