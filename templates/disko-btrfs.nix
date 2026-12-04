# Single disk: GPT, 1G ESP at /boot, btrfs @root/@home/@nix, swap = zram.
disk:
let
  opts = [
    "compress=zstd"
    "noatime"
  ];
  sub = mountpoint: { inherit mountpoint; } // { mountOptions = opts; };
in
{
  disko.devices.disk.main = {
    device = disk;
    content.type = "gpt";
    content.partitions.ESP.size = "1G";
    content.partitions.ESP.type = "EF00";
    content.partitions.ESP.content.type = "filesystem";
    content.partitions.ESP.content.format = "vfat";
    content.partitions.ESP.content.mountpoint = "/boot";
    content.partitions.ESP.content.mountOptions = [ "umask=0077" ];
    content.partitions.root.size = "100%";
    content.partitions.root.content.type = "btrfs";
    content.partitions.root.content.extraArgs = [ "-f" ];
    content.partitions.root.content.subvolumes = {
      "@root" = sub "/";
      "@home" = sub "/home";
      # No mountpoint: created before @home mounts, stays at /home/.snapshots for snapper.
      "@home/.snapshots" = { };
      "@nix" = sub "/nix";
    };
  };
}
