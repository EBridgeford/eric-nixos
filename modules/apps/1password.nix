# 1Password desktop app (NixOS only; the Mac host never imports nixos aspects).
# polkitPolicyOwners lets the user unlock 1Password with system auth and use
# browser/CLI integration. The package is unfree; allowUnfree is set in nix.nix.
{ config, ... }:
let
  inherit (config) meta;
in
{
  flake.modules.nixos.onepassword = {
    programs._1password-gui = {
      enable = true;
      polkitPolicyOwners = [ meta.username ];
    };
  };
}
