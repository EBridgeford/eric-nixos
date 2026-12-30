# For any UEFI PC, so that the installer image can carry the finished system before it has seen the machine; the KVM
# module loads by itself. scripts/install.sh without that image, and scripts/migrate.sh, write the machine's own here.
{ lib, modulesPath, ... }:
{
  imports = [ (modulesPath + "/installer/scan/not-detected.nix") ];
  boot.initrd.availableKernelModules = [
    "nvme"
    "vmd" # Intel boards that hide NVMe drives behind their RAID controller
    "ahci"
    "xhci_pci"
    "thunderbolt"
    "usbhid"
    "usb_storage"
    "sd_mod"
  ];
  hardware.cpu.intel.updateMicrocode = lib.mkDefault true; # system.nix has AMD's
}