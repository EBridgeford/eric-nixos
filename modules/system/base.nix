# Machine basics shared by every host: boot loader, networking/locale, firmware/microcode/swap, disko module, home-manager wiring.
{ config, inputs, ... }:
let
  inherit (config) meta;
in
{
  flake.modules.nixos.base = {
    # UEFI + systemd-boot on both machines (see scripts/migrate.sh for the GRUB check).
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

    # Network and time zone. i18n.defaultLocale is left at the nixpkgs default
    # (en_US.UTF-8), so it is not set here.
    networking.networkmanager.enable = true;
    time.timeZone = meta.timeZone;

    # CPU microcode, firmware, and swap.
    hardware.cpu.amd.updateMicrocode = true;
    hardware.enableRedistributableFirmware = true;
    services.fwupd.enable = true;
    # Balanced/performance power profiles; tlp and auto-cpufreq are deliberately
    # not enabled because power-profiles-daemon conflicts with both.
    services.power-profiles-daemon.enable = true;
    # SMART disk health monitoring; failures go to the journal.
    services.smartd.enable = true;
    zramSwap.enable = true;
    # zram is the only swap: pages are compressed and only allocated when used,
    # so give it all of RAM (the default 50% cap can OOM big builds).
    zramSwap.memoryPercent = 100;

    # disko module; _disko.nix next to a host file supplies the actual layout.
    # home-manager as a NixOS module; users and HM aspects are wired up in modules/users/user.nix.
    imports = [
      inputs.disko.nixosModules.disko
      inputs.home-manager.nixosModules.home-manager
    ];
    home-manager = {
      useGlobalPkgs = true;
      useUserPackages = true;
      backupFileExtension = "hm-backup";
    };
  };
}
