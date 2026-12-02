# CPU microcode, firmware, and swap.
_: {
  flake.modules.nixos.hardware = _: {
    hardware.cpu.amd.updateMicrocode = true;
    hardware.enableRedistributableFirmware = true;
    services.fwupd.enable = true;
    zramSwap.enable = true;
    # zram is the only swap: pages are compressed and only allocated when used,
    # so give it all of RAM (the default 50% cap can OOM big builds).
    zramSwap.memoryPercent = 100;
  };
}
