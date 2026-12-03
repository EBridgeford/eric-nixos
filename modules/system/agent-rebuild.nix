# One passwordless command so a coding agent (running as the user) can activate
# config changes: `sudo -n /run/current-system/sw/bin/nixos-agent-test`.
# This is root-equivalent, since it activates whatever the user-writable flake says.
# `test` leaves the boot default alone, so a reboot undoes a mistake.
{ config, ... }:
let
  inherit (config) meta;
in
{
  flake.modules.nixos.agent-rebuild =
    { config, pkgs, ... }:
    let
      agent-test = pkgs.writeShellApplication {
        name = "nixos-agent-test";
        runtimeInputs = [ config.system.build.nixos-rebuild ];
        text = ''
          exec nixos-rebuild test --flake "/home/${meta.username}/${meta.repoDir}#${config.networking.hostName}"
        '';
      };
    in
    {
      environment.systemPackages = [ agent-test ];
      security.sudo-rs.extraRules = [
        {
          users = [ meta.username ];
          commands = [
            {
              # The trailing "" forbids any arguments.
              command = ''/run/current-system/sw/bin/nixos-agent-test ""'';
              options = [ "NOPASSWD" ];
            }
          ];
        }
      ];
    };
}
