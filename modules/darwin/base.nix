# Base nix-darwin layer shared by every Mac: Determinate Nix owns the daemon,
# home-manager integration, bash instead of macOS' 3.2, and the CLI tools the
# NixOS hosts also get.
{ config, inputs, ... }:
let
  inherit (config) meta;
in
{
  flake.modules.darwin.base =
    { pkgs, ... }:
    {
      imports = [
        inputs.home-manager.darwinModules.home-manager
        # comma/nix-index, parity with the NixOS dev-tools aspect.
        inputs.nix-index-database.darwinModules.nix-index
      ];

      home-manager = {
        useGlobalPkgs = true;
        useUserPackages = true;
        backupFileExtension = "hm-backup";
      };

      # Determinate Nix manages the daemon and /etc/nix. Letting nix-darwin
      # write nix.conf would fight it, so leave nix.settings alone too.
      nix.enable = false;

      nixpkgs.hostPlatform = "aarch64-darwin";
      nixpkgs.config.allowUnfree = true; # claude-code

      # /bin/bash is 3.2; install a modern bash and make it a valid login shell.
      # nix-darwin's zsh default is intentionally left alone; the user runs
      # chsh once (see modules/darwin/user.nix).
      programs.bash.enable = true;
      environment.shells = [ pkgs.bashInteractive ];

      programs.nix-index-database.comma.enable = true;

      environment.systemPackages = with pkgs; [
        nh
        nvd
        nix-output-monitor
        git
      ];

      time.timeZone = meta.timeZone;
    };
}
