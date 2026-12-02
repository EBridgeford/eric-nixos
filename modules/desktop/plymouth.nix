# Graphical boot splash. The theme comes from stylix (targets.plymouth), and
# greetd already waits for plymouth-quit-wait.service before starting.
_: {
  flake.modules.nixos.plymouth = { lib, ... }: {
    boot.plymouth.enable = true;
    # Quiet boot: only warnings and errors reach the console (default is 4).
    # mkDefault so the NixOS VM test's instrumentation (level 7) can override it.
    boot.consoleLogLevel = lib.mkDefault 3;
    # boot.plymouth adds "splash" itself; the rest suppress initrd/udev chatter.
    boot.kernelParams = [
      "quiet"
      "udev.log_priority=3"
      "rd.systemd.show_status=auto"
    ];
  };
}
