{
  config,
  lib,
  inputs,
  ...
}:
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
      ];
    }
  ) config.configurations.nixos;
}
