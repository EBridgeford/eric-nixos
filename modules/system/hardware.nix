# CPU microcode, firmware, and swap.
_:
{
  flake.modules.nixos.hardware = _: {
    hardware.cpu.amd.updateMicrocode = true;
    hardware.enableRedistributableFirmware = true;
    services.fwupd.enable = true;
    zramSwap.enable = true;
  };
}
