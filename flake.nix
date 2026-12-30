{
  description = "NixOS desktops and a nix-darwin Mac: Hyprland, home-manager, flake-parts + import-tree";

  # The inputs are tack's: .tack/pins.toml. Every *.nix under ./modules is a flake-parts module (paths containing
  # "/_" are skipped).
  outputs =
    { self, ... }:
    let
      tack = import ./.tack;
      # Workaround for tack issue 268 (.tack/pins.toml): hand base16.nix the nixpkgs it forgets to declare.
      base16 = {
        outPath = tack.base16;
      }
      // (import "${tack.base16}/flake.nix").outputs {
        self = base16;
        inherit (tack) nixpkgs fromYaml;
      };
      pins = tack { overrides = { inherit base16; }; };
      # flake-parts reads the inputs from self too.
      inputs = pins // {
        self = self // {
          inputs = pins;
        };
      };
    in
    inputs.flake-parts.lib.mkFlake { inherit inputs; } (inputs.import-tree ./modules);
}
