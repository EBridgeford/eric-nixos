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

  # The Mac keeps its existing hostname (the config is selected with -H
  # macbook), so no networking.hostName is set here. It has no generated
  # per-host files, so hostFiles is not reused either.
  options.configurations.darwin = lib.mkOption {
    description = "nix-darwin hosts. Each entry contributes flake.darwinConfigurations.<name>.";
    type = lib.types.lazyAttrsOf (
      lib.types.submodule {
        options.module = lib.mkOption {
          type = lib.types.deferredModule;
          description = "nix-darwin module for this host.";
        };
      }
    );
    default = { };
  };

  config.flake.darwinConfigurations = lib.mapAttrs (
    _name: c:
    inputs.nix-darwin.lib.darwinSystem {
      modules = [ c.module ];
    }
  ) config.configurations.darwin;

  config.flake.nixosConfigurations = lib.mapAttrs (
    name: c:
    inputs.nixpkgs.lib.nixosSystem {
      modules = [
        c.module
        { networking.hostName = lib.mkDefault name; }
        # A git+file flake only sees tracked files, so an untracked generated
        # _disko.nix leaves fileSystems empty and every rebuild fails.
        ({ config, ... }: {
          assertions = [
            {
              assertion = config.fileSystems ? "/";
              message = "${name}: no root filesystem. If this host was installed with scripts/install.sh, modules/hosts/${name}/_disko.nix is probably untracked by git (Nix only sees tracked files): run `git add modules/hosts/${name}`.";
            }
          ];
        })
      ]
      ++ hostFiles name;
    }
  ) config.configurations.nixos;
}
