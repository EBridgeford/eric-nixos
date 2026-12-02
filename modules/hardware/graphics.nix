# Graphics stack. Mesa/amdgpu, VA-API, 32-bit drivers for Steam/Wine.
_: {
  flake.modules.nixos.graphics = {
    hardware.graphics = {
      enable = true;
      enable32Bit = true;
    };
  };
}
