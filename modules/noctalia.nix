# The Noctalia shell: bar, launcher, notifications, lock, idle, wallpaper, night light, clipboard and polkit agent.
_: {
  flake.modules.homeManager.workstation = {
    programs.noctalia = {
      enable = true;
      systemd.enable = true;
      settings.shell.setup_wizard_enabled = false;
    };
  };
}
