# Steam and Proton, the same on both desktops; the GPU drivers are in modules/hosts/<host>.
# Launch options are per game and live in Steam (README, "Games").
{ config, ... }:
let
  inherit (config) meta;
in
{
  flake.modules.nixos.workstation =
    { pkgs, ... }:
    {
      programs = {
        # Also turns on 32-bit graphics and audio, and the controllers' udev rules.
        steam = {
          enable = true;
          extraCompatPackages = [ pkgs.proton-ge-bin ];
        };
        # `gamemoderun %command%`: besides its tuning, it holds off the idle lock, which a silent game played with a
        # controller would otherwise reach.
        gamemode.enable = true;
        gamescope.enable = true; # for a game that loses the pointer or misbehaves in a tiling compositor
      };
      users.users.${meta.username}.extraGroups = [ "gamemode" ]; # lets its helpers run without a password prompt
      # Proton uses /dev/ntsync when it exists; the kernel has it as a module that nothing else loads.
      boot.kernelModules = [ "ntsync" ];
      # A Steam library outside the /home snapshots, which would keep every deleted or updated game for weeks.
      systemd.tmpfiles.rules = [
        "d /home/${meta.username}/.nosnap/steam 0755 ${meta.username} users -"
      ];
    };
}
