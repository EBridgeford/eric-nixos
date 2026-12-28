{
  description = "NixOS desktops and a nix-darwin Mac: Hyprland, home-manager, flake-parts + import-tree";

  # Every *.nix under ./modules is a flake-parts module (paths containing "/_" are skipped).
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
  inputs.nixpkgs-master.url = "github:NixOS/nixpkgs/master"; # Neovim and claude-code
  # OpenCode from its own flake, pinned to a release tag (modules/opencode.nix). Its nixpkgs is not
  # followed: the flake's fixed-output node_modules hash is computed with the bun of its own pin.
  inputs.opencode.url = "github:anomalyco/opencode/v2.6.7";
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
  # Forge (modules/forge.nix), v0.2.4. Its nixpkgs is not followed: the codegen plugin is built for the exact rustc
  # its own lock pins.
  inputs.forge.url = "github:0xtlt/forge/8df6d5b6ec4eaeced5cf2ca24384caf62c3503e9";
  # git-sap: the Linux/btrfs fork of rtzll/sap that agent worktrees are made with (modules/worktrees.nix), pinned to a
  # commit. Its flake packages the Blood 0.0.23 release and builds git-sap with it.
  inputs.sap.url = "github:EBridgeford/sap/758a2ab61e13f353e892ab979e114179c05936e2";
  inputs.sap.inputs.nixpkgs.follows = "nixpkgs";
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
  inputs.stylix.url = "github:nix-community/stylix/release-26.11";
  inputs.stylix.inputs.nixpkgs.follows = "nixpkgs";
  inputs.stylix.inputs.flake-parts.follows = "flake-parts";
  inputs.nix-index-database.url = "github:nix-community/nix-index-database";
  inputs.nix-index-database.inputs.nixpkgs.follows = "nixpkgs";

  outputs = inputs: inputs.flake-parts.lib.mkFlake { inherit inputs; } (inputs.import-tree ./modules);
}
