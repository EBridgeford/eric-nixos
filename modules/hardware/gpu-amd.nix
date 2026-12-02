# AMD integrated GPU host. amdgpu/mesa come from hardware.graphics.
_: {
  flake.modules.nixos.gpu-amd = { pkgs, ... }: {
    boot.kernelPackages = pkgs.linuxPackages_latest; # newest amdgpu fixes for recent APUs
    hardware.amdgpu.initrd.enable = true; # load amdgpu early -> correct resolution at boot
    environment.systemPackages = [ pkgs.nvtopPackages.amd ];
  };
}
