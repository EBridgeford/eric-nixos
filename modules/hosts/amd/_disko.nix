# Rendered into modules/hosts/<host>/_disko.nix by scripts/install.sh (/dev/disk/by-id/nvme-CT1000P3PSSD8_25164F892B05 is replaced).
# Single disk: GPT, 1G ESP at /boot, btrfs with @root/@home/@nix subvolumes
# plus a nested @home/.snapshots subvolume (no mountpoint: it appears at
# /home/.snapshots for snapper). Swap = zram.
{
  disko.devices.disk.main = {
    type = "disk";
    device = "/dev/disk/by-id/nvme-CT1000P3PSSD8_25164F892B05";
    content = {
      type = "gpt";
      partitions = {
        ESP = {
          size = "1G";
          type = "EF00";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot";
            mountOptions = [ "umask=0077" ];
          };
        };
        root = {
          size = "100%";
          content = {
            type = "btrfs";
            extraArgs = [ "-f" ];
            subvolumes = {
              "@root" = {
                mountpoint = "/";
                mountOptions = [
                  "compress=zstd"
                  "noatime"
                ];
              };
              "@home" = {
                mountpoint = "/home";
                mountOptions = [
                  "compress=zstd"
                  "noatime"
                ];
              };
              # Nested inside @home: no mountpoint, created before @home is
              # mounted (disko mkdir -p's the parent then creates the subvolume).
              "@home/.snapshots" = { };
              "@nix" = {
                mountpoint = "/nix";
                mountOptions = [
                  "compress=zstd"
                  "noatime"
                ];
              };
            };
          };
        };
      };
    };
  };
}
