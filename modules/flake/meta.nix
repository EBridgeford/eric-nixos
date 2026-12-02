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
        fullName = lib.mkOption {
          type = lib.types.str;
          description = "Full name, used for git commits.";
        };
        email = lib.mkOption {
          type = lib.types.str;
          description = "Email address, used for git commits.";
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
          description = "Directory name of this repo under the user's home (repo lives at /home/<username>/<repoDir>).";
        };
      };
    };
  };

  config.meta = {
    username = "eric";
    fullName = "Your Name";
    email = "you@example.com";
    timeZone = "America/New_York";
    nvimRepo = "https://github.com/EBridgeford/nvim";
    repoDir = "eric-nixos";
  };
}
