# Host: the Mac (aarch64-darwin). Config is selected with -H macbook; the
# hostname stays the machine's existing one, so networking.hostName is unset.
{ config, ... }:
let
  darwin = config.flake.modules.darwin;
in
{
  configurations.darwin.macbook.module = {
    imports = with darwin; [
      base
      user
      stylix
    ];

    # nix-darwin uses an integer state version (modules/system/version.nix);
    # 7 is the default for the pinned 26.11 release. Never bump it to
    # "upgrade": it only selects compatibility defaults for existing state.
    system.stateVersion = 7;
  };
}
