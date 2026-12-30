{
  description = "NixOS desktops and a nix-darwin Mac: niri with Noctalia, home-manager, flake-parts + import-tree";

  # The inputs are tack's: .tack/pins.toml. Every *.nix under ./modules is a flake-parts module (paths containing
  # "/_" are skipped).
  outputs =
    { self, ... }:
    let
      tack = import ./.tack;
      # Workaround for tack issue 268 (.tack/pins.toml): hand base16.nix the nixpkgs it forgets to declare.
      base16 = (import "${tack.base16}/flake.nix").outputs {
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
      # tack evaluates pins.lock.json and ignores a url edited in pins.toml until `tack update` runs, so refuse that.
      # (Shorturls, groups or top-level follows would need more than this comparison.)
      declared =
        builtins.mapAttrs (_: pin: pin.url)
          (fromTOML (builtins.readFile ./.tack/pins.toml)).inputs;
      locked = (builtins.fromJSON (builtins.readFile ./.tack/pins.lock.json))."$declared";
    in
    assert declared == locked || throw ".tack/pins.toml changed without `tack update`";
    inputs.flake-parts.lib.mkFlake { inherit inputs; } (inputs.import-tree ./modules);
}
