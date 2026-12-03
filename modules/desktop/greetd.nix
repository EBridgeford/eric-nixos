# Login: greetd + tuigreet, launching Hyprland's own start-hyprland wrapper.
_: {
  flake.modules.nixos.greetd = { config, pkgs, ... }: {
    # useTextGreeter pins greetd to tty1 (TTYReset/TTYVTDisallocate) and sends
    # stderr to the journal so boot messages do not scribble over the TUI.
    # --remember-session (needs --remember) pre-selects the last session.
    services.greetd = {
      enable = true;
      useTextGreeter = true;
      settings.default_session = {
        command = "${pkgs.tuigreet}/bin/tuigreet --time --remember --remember-session --asterisks --cmd ${config.programs.hyprland.package}/bin/start-hyprland";
        user = "greeter";
      };
    };
  };
}
