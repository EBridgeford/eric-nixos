{
  config,
  lib,
  inputs,
  ...
}:
let
  # Generated per-host files live in modules/hosts/<name>/_*.nix and are picked
  # up automatically, so a host's default.nix only lists its aspects.
  hostFiles =
    name:
    map (f: ../hosts + "/${name}/${f}") (
      builtins.filter (f: builtins.pathExists (../hosts + "/${name}/${f}")) [
        "_hardware-configuration.nix"
        "_disko.nix"
        "_carried-over.nix"
      ]
    );
in
{
  options.configurations.nixos = lib.mkOption {
    description = "NixOS hosts. Each entry contributes flake.nixosConfigurations.<name>.";
    type = lib.types.lazyAttrsOf (
      lib.types.submodule {
        options.module = lib.mkOption {
          type = lib.types.deferredModule;
          description = "NixOS module for this host.";
        };
      }
    );
    default = { };
  };

  config.flake.nixosConfigurations = lib.mapAttrs (
    name: c:
    inputs.nixpkgs.lib.nixosSystem {
      modules = [
        c.module
        { networking.hostName = lib.mkDefault name; }
      ]
      ++ hostFiles name;
    }
  ) config.configurations.nixos;
}
