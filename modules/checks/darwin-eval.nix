{
  config,
  lib,
  ...
}:
{
  perSystem =
    { pkgs, system, ... }:
    {
      # CI runs `nix flake check --all-systems --no-build`, and Nix only
      # evaluates a known-but-unchecked output like darwinConfigurations lazily:
      # it never forces the Mac's drvPath. Deriving a check from each
      # configuration forces its full evaluation (without building it) so a
      # broken Mac config fails CI on Linux runners too.
      checks = lib.optionalAttrs (system == "aarch64-darwin") (
        lib.mapAttrs' (
          name: cfg:
          lib.nameValuePair "darwin-${name}" (
            pkgs.writeText "darwin-${name}-eval" (builtins.unsafeDiscardStringContext cfg.system.drvPath)
          )
        ) config.flake.darwinConfigurations
      );
    };
}
