# UEFI + systemd-boot on both machines (see scripts/migrate.sh for the GRUB check).
_:
{
  flake.modules.nixos.boot = _: {
    boot.loader.systemd-boot.enable = true;
    boot.loader.systemd-boot.configurationLimit = 10;
    boot.loader.efi.canTouchEfiVariables = true;
  };
}
