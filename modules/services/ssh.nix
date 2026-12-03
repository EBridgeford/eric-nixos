# Key-only SSH so the Mac can log into the installed machines.
{ config, ... }:
let
  inherit (config) meta;
in
{
  flake.modules.nixos.ssh = {
    services.openssh = {
      enable = true;
      # Key-only: no password, no keyboard-interactive, never root.
      settings = {
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
        PermitRootLogin = "no";
      };
      # openFirewall defaults to true, so port 22 is opened automatically.
    };

    # The keys allowed to log in as the user (kept comment-free in meta).
    users.users.${meta.username}.openssh.authorizedKeys.keys = meta.sshKeys;

    # avahi + nssmdns4 are already on for printing; publishing makes the box
    # reachable from the Mac as <hostname>.local. (26.11 settings form.)
    services.avahi.settings.publish = {
      "disable-publishing" = false;
      publish-addresses = true;
    };
  };
}
