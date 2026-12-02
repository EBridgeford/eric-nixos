# Nix daemon settings, the `nh` helper, and baseline CLI packages.
{
  config,
  lib,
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
      # Flake-only. nixpkgs' own flake module already points the `nixpkgs`
      # registry entry and NIX_PATH at the locked nixpkgs.
      nix.channel.enable = false;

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
