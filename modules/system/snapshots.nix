# Hourly snapper snapshots of /home and a monthly btrfs scrub of /.
#
# snapper needs /home/.snapshots to exist as a btrfs subvolume of @home; the
# disko template creates @home/.snapshots for that reason. Hosts migrated from
# an existing install (where /home is not a btrfs mount) get no snapper config:
# both options are gated on the filesystem type actually mounted.
{ config, ... }:
let
  inherit (config) meta;
in
{
  flake.modules.nixos.snapshots =
    { config, lib, ... }:
    let
      homeIsBtrfs = (config.fileSystems."/home".fsType or "") == "btrfs";
      rootIsBtrfs = (config.fileSystems."/".fsType or "") == "btrfs";
    in
    {
      services.snapper = lib.mkIf homeIsBtrfs {
        snapshotInterval = "hourly";
        cleanupInterval = "1d";
        configs.home = {
          SUBVOLUME = "/home";
          ALLOW_USERS = [ meta.username ];
          TIMELINE_CREATE = true;
          TIMELINE_CLEANUP = true;
          TIMELINE_LIMIT_HOURLY = 24;
          TIMELINE_LIMIT_DAILY = 7;
          TIMELINE_LIMIT_WEEKLY = 4;
          TIMELINE_LIMIT_MONTHLY = 6;
          TIMELINE_LIMIT_YEARLY = 0;
        };
      };

      services.btrfs.autoScrub = lib.mkIf rootIsBtrfs {
        enable = true;
        interval = "monthly";
        fileSystems = [ "/" ];
      };
    };
}
