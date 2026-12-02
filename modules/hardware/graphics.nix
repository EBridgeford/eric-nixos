# Graphics stack (Mesa/amdgpu, VA-API). 32-bit drivers are not needed yet;
# programs.steam turns hardware.graphics.enable32Bit on by itself when added.
_: {
  flake.modules.nixos.graphics = {
    hardware.graphics.enable = true;
  };
}
