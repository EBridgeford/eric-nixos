{
  perSystem =
    { pkgs, config, ... }:
    {
      devShells.default = pkgs.mkShellNoCC {
        packages = [
          config.treefmt.build.wrapper
          pkgs.nh
          pkgs.nixd
          pkgs.nix-output-monitor
          pkgs.nvd
        ];
      };
    };
}
