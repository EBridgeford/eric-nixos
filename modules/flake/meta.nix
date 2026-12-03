{ lib, ... }:
{
  options.meta = lib.mkOption {
    description = "Personal values shared across the whole flake. This is the block you edit.";
    type = lib.types.submodule {
      options = {
        username = lib.mkOption {
          type = lib.types.str;
          description = "Login name on both machines.";
        };
        darwinUsername = lib.mkOption {
          type = lib.types.str;
          description = "macOS login name on the Mac; differs from username.";
        };
        timeZone = lib.mkOption {
          type = lib.types.str;
          description = "IANA time zone for both machines.";
        };
        nvimRepo = lib.mkOption {
          type = lib.types.str;
          description = "Git URL of the Neovim configuration repository.";
        };
        repoDir = lib.mkOption {
          type = lib.types.str;
          description = "Directory name of this repo under the user's home (repo lives at /home/<username>/<repoDir> on NixOS and /Users/<darwinUsername>/<repoDir> on the Mac).";
        };
        sshKeys = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          description = "Public SSH keys allowed to log in as the user (no comments, to keep hostnames out of the repo).";
        };
      };
    };
  };

  config.meta = {
    username = "eric";
    darwinUsername = "ericbridgeford";
    timeZone = "America/New_York";
    nvimRepo = "https://github.com/EBridgeford/nvim";
    repoDir = "eric-nixos";
    sshKeys = [
      "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABgQDDD7yxu4OEHaArTMcdBZiupjcpIsvDJFV7vpp8Yj2W8gzGz80o44Jnv6e32xhWpX/UGpLreYBTFTpZvlrf2hiYDHxvFOG2vc47BqzSzdHEpBZwZ1aEuxtpQn7qR1PtclXgMrpYK8tU4EZR27ZUQTb1ilc+wUCVcAHapttNetEjLmvKWayz1TlYqbOM8zN4m7uUTLw+MgrmJ6+LkeCVNQ+HbTadI/egEfxLoswHX+4nzLLgv9lZ9aTlPxAVweZCZhW37QRWy3pbhHEjAKMI1kE2lVS+/LKbVz31lj3MjWl6c46NjnligXe1xyFpZfm0I6NDwaLPT7Z0TgY6YzsAC1bU0pBZkucpLVIg6pWS8UsAWMpD5GDSnOJ+YZVxToTloOlCnEovNrk213VRJMDL5hl+QtRMbiIQv4gR/vjpaXCI0/lsH33aQAglXmb033EThprm/fb0qpuN+ulpnrkBhNK+6KKigVY8mGzD0aH9nd4edFd6IIRS/Fv4rBEmldYureE="
    ];
  };
}
