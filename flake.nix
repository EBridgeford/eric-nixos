{
  description = "NixOS desktops and a nix-darwin Mac: Hyprland, home-manager, flake-parts + import-tree";

  # Every *.nix under ./modules is a flake-parts module (paths containing "/_" are skipped).
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
  inputs.nixpkgs-master.url = "github:NixOS/nixpkgs/master"; # Neovim only
  # OpenCode from its own flake, pinned to a release tag (modules/opencode.nix). Its nixpkgs is not
  # followed: the flake's fixed-output node_modules hash is computed with the bun of its own pin.
  inputs.opencode.url = "github:anomalyco/opencode/v2.6.6";
  # opencode-native-test: the client from the fork's native-multi-server branch, on the server above
  # (modules/opencode.nix). After pushing the branch: nix flake update opencode-test
  inputs.opencode-test.url = "github:EBridgeford/opencode/native-multi-server";
  inputs.opencode-test.flake = false;
  # whatsup (modules/whatsup.nix)
  inputs.whatsup.url = "github:EBridgeford/whatsup";
  inputs.whatsup.inputs.nixpkgs.follows = "nixpkgs";
  # dulynoted (modules/dulynoted.nix)
  inputs.dulynoted.url = "github:EBridgeford/dulynoted";
  inputs.dulynoted.inputs.nixpkgs.follows = "nixpkgs";
  # Forge (modules/forge.nix), at a-rust-project's revision. Its nixpkgs is not followed: the codegen plugin is built
  # for the exact rustc its own lock pins.
  inputs.forge.url = "github:0xtlt/forge/f1f01fa1be793941d5d5b0ef464257a4d76b0422";
  # git-twig (modules/worktrees.nix): copy-on-write worktrees, built from source at this commit (v0.9.0 + CI).
  inputs.git-twig.url = "github:leostera/git-twig/4dc8826dd209516cb5a1cbc37642151dbebc84d5";
  inputs.git-twig.flake = false;
  inputs.flake-parts.url = "github:hercules-ci/flake-parts";
  inputs.flake-parts.inputs.nixpkgs-lib.follows = "nixpkgs";
  inputs.import-tree.url = "github:denful/import-tree";
  inputs.home-manager.url = "github:nix-community/home-manager/release-26.11";
  inputs.home-manager.inputs.nixpkgs.follows = "nixpkgs";
  inputs.nix-darwin.url = "github:nix-darwin/nix-darwin/nix-darwin-26.11";
  inputs.nix-darwin.inputs.nixpkgs.follows = "nixpkgs";
  inputs.disko.url = "github:nix-community/disko/latest";
  inputs.disko.inputs.nixpkgs.follows = "nixpkgs";
  inputs.treefmt-nix.url = "github:numtide/treefmt-nix";
  inputs.treefmt-nix.inputs.nixpkgs.follows = "nixpkgs";
  inputs.stylix.url = "github:nix-community/stylix";
  inputs.stylix.inputs.nixpkgs.follows = "nixpkgs";
  inputs.stylix.inputs.flake-parts.follows = "flake-parts";
  inputs.nix-index-database.url = "github:nix-community/nix-index-database";
  inputs.nix-index-database.inputs.nixpkgs.follows = "nixpkgs";

  outputs = inputs: inputs.flake-parts.lib.mkFlake { inherit inputs; } (inputs.import-tree ./modules);
}
