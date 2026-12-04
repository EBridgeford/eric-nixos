# PLACEHOLDER: scripts/install.sh or scripts/migrate.sh overwrites this on the target.
{ lib, ... }:
{
  warnings = [ "modules/hosts/nvidia/_hardware-configuration.nix is still the placeholder" ];
  boot.initrd.availableKernelModules = [ "nvme" "xhci_pci" "ahci" "usbhid" "sd_mod" ];
  boot.kernelModules = [ "kvm-amd" ];
  fileSystems."/" = lib.mkDefault { device = "/dev/disk/by-label/PLACEHOLDER"; fsType = "ext4"; };
  fileSystems."/boot" = lib.mkDefault { device = "/dev/disk/by-label/PLACEHOLDER-ESP"; fsType = "vfat"; };
}
