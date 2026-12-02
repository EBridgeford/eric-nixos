# Nix daemon settings, the `nh` helper, and baseline CLI packages.
{
  config,
  lib,
  inputs,
  ...
}:
let
  inherit (config) meta;
in
{
  flake.modules.nixos.nix =
    { pkgs, ... }:
    {
      nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
      nixpkgs.config.allowUnfree = true; # nvidia driver, claude-code, steam later

      nix.settings = {
        experimental-features = [
          "nix-command"
          "flakes"
        ];
        trusted-users = [
          "root"
          "@wheel"
        ];
        auto-optimise-store = true;
      };
      nix.channel.enable = false; # flake-only; NIX_PATH/registry come from the flake
      # Channels are off, so point the registry and NIX_PATH at the locked nixpkgs.
      nix.registry.nixpkgs.flake = inputs.nixpkgs;
      nix.nixPath = [ "nixpkgs=${inputs.nixpkgs}" ];

      # nh: nicer rebuilds ("nh os switch") + scheduled GC of old generations
      programs.nh = {
        enable = true;
        flake = "/home/${meta.username}/${meta.repoDir}";
        clean.enable = true;
        clean.extraArgs = "--keep-since 14d --keep 10";
      };

      # Lets prebuilt dynamically-linked binaries run (e.g. language servers that
      # OpenCode downloads on demand). Harmless if unused.
      programs.nix-ld.enable = true;

      environment.systemPackages = with pkgs; [
        git
        curl
        wget
        vim
        htop
        pciutils
        usbutils
        nvd
        nix-output-monitor
      ];
    };
}
