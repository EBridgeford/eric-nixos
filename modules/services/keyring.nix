# gnome-keyring at login, polkit, and the keyring GUI.
_: {
  flake.modules.nixos.keyring = {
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
}
