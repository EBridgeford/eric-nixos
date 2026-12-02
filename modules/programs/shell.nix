{
  flake.modules.homeManager.shell =
    { pkgs, ... }:
    {
      programs.zsh = {
        enable = true;
        enableCompletion = true;
        autosuggestion.enable = true;
        syntaxHighlighting.enable = true;
        history = {
          size = 50000;
          ignoreDups = true;
          share = true;
        };
        shellAliases = {
          ll = "eza -l --git";
          la = "eza -la --git";
          rebuild = "nh os switch";
          update = "nh os switch --update";
        };
      };

      programs.starship.enable = true;
      programs.zoxide.enable = true;
      programs.fzf.enable = true;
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
