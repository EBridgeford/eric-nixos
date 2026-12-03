# The home-manager aspects every platform gets. Both the NixOS user and the
# Mac's user import this one list, so the two machines cannot drift apart.
{ config, ... }:
let
  hm = config.flake.modules.homeManager;
in
{
  flake.modules.homeManager.cli = {
    imports = with hm; [
      shell
      git
      terminal
      tmux
      neovim
      ai
    ];
  };
}
