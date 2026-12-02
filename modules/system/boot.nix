# UEFI + systemd-boot on both machines (see scripts/migrate.sh for the GRUB check).
_: {
  flake.modules.nixos.boot = _: {
    boot.loader.systemd-boot.enable = true;
    boot.loader.systemd-boot.configurationLimit = 10;
    boot.loader.efi.canTouchEfiVariables = true;
    # Entries carry a boot counter: systemd-bless-boot marks a generation good at
    # boot-complete.target, and a generation that never gets there is skipped in
    # favour of an older one instead of looping forever.
    boot.loader.systemd-boot.bootCounting.enable = true;
    # The kernel cmdline editor lets anyone at the console boot with init=/bin/sh
    # and get a root shell without a password.
    boot.loader.systemd-boot.editor = false;
  };
}
