{
  flake.modules.homeManager.shell =
    { lib, pkgs, ... }:
    {
      # bash on every host (Linux and macOS). No zsh, no ble.sh.
      # starship/zoxide/fzf/direnv/eza hook into bash via home.shell.* defaults
      # (enableBashIntegration defaults to true), so no per-shell flags here.
      programs.bash = {
        enable = true;
        historySize = 50000;
        historyFileSize = 50000;
        historyControl = [ "ignoredups" ];
        shellAliases = {
          ll = "eza -l --git";
          la = "eza -la --git";
          # mkDefault: the darwin user module overrides these with nh darwin switch
          rebuild = lib.mkDefault "nh os switch";
          update = lib.mkDefault "nh os switch --update";
        };
      };

      # Ctrl-R: atuin's bash init is appended (default priority) after fzf's,
      # which HM emits at mkOrder 200, so atuin's binding wins.
      # No settings: the Mac keeps its existing ~/.config/atuin.
      programs.atuin.enable = true;

      programs.yazi = {
        enable = true;
        shellWrapperName = "y";
        settings.mgr = {
          sort_by = "natural";
          linemode = "size_and_mtime";
        };
      };

      programs.starship.enable = true;
      programs.zoxide.enable = true;
      programs.fzf = {
        enable = true;
        # atuin (default init priority) is sourced after fzf's bash hook, so it
        # would own Ctrl-R anyway; disable fzf's binding explicitly instead of
        # relying on load order, which also silences HM's Ctrl-R warning.
        historyWidget.bash.command = "";
      };
      programs.eza.enable = true;
      programs.bat.enable = true;
      programs.btop.enable = true;
      programs.direnv = {
        enable = true;
        nix-direnv.enable = true; # per-project dev shells via .envrc "use flake"
      };

      home.sessionVariables = {
        EDITOR = "nvim";
        VISUAL = "nvim";
      };

      home.packages = with pkgs; [
        ripgrep
        fd
        jq
        tree
        file
        unzip
        just
        lazygit
      ];
    };
}
