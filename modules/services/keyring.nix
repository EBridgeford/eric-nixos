# gnome-keyring at login, polkit, and the keyring GUI.
{ config, ... }:
let
  hm = config.flake.modules.homeManager;
in
{
  flake.modules.nixos.keyring = {
    home-manager.sharedModules = [ hm.keyring ];

    services.gnome.gnome-keyring.enable = true;
    security.polkit.enable = true;
    programs.seahorse.enable = true; # GUI for the gnome-keyring

    # greetd's PAM service is the "login" stack (auth substack login / session
    # include login), and login already has pam_gnome_keyring (the gnome-keyring
    # module sets security.pam.services.login.enableGnomeKeyring), so the keyring
    # unlocks at greetd login. Setting enableGnomeKeyring on the greetd service
    # would be a no-op: greetd sets useDefaultRules = false, so no extra rules
    # are merged in.
  };

  flake.modules.homeManager.keyring = _: {
    # gnome-keyring also enables gcr-ssh-agent, but its socket unit only exports
    # SSH_AUTH_SOCK into the systemd *user manager* environment. Hyprland is
    # started by greetd (not by systemd --user), so neither it nor the apps it
    # spawns would ever see the agent and ssh/git would have no key. Export the
    # socket as a session variable too (Hyprland's own env is set in
    # modules/desktop/hyprland.lua). The shell expands XDG_RUNTIME_DIR at login.
    home.sessionVariables.SSH_AUTH_SOCK = "\${XDG_RUNTIME_DIR:-/run/user/$UID}/gcr/ssh";
  };
}
