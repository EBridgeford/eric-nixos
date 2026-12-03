{
  description = "Two NixOS 26.11 desktops + a nix-darwin Mac, Hyprland (Lua config) + home-manager, dendritic (flake-parts + import-tree)";

  # Dendritic layout: every *.nix under ./modules is a flake-parts module,
  # auto-imported by import-tree. Files under paths containing "/_" are skipped
  # (generated plain-NixOS files) and imported explicitly instead.
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    # Used only for fast-moving apps (OpenCode); everything else stays on 26.11.
    # Tracks nixpkgs master (not nixos-unstable) to get OpenCode bumps days earlier;
    # master isn't gated by Hydra, so the build may not be binary-cached yet.
    # (The upstream github:anomalyco/opencode flake was tried and its node_modules
    # hash was stale at v2.4.3, v2.4.4 and dev, so it did not build.)
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/master";
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    import-tree.url = "github:denful/import-tree";
    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/nix-darwin-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    disko = {
      url = "github:nix-community/disko/latest";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    stylix = {
      url = "github:nix-community/stylix";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
    };
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = inputs: inputs.flake-parts.lib.mkFlake { inherit inputs; } (inputs.import-tree ./modules);
}
