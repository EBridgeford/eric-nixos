{
  flake.modules.homeManager.git =
    { config, ... }:
    {
      programs.git = {
        enable = true;
        # Your name and email live in ~/.config/git/identity, not in this repo. Create it with:
        #   git config --file ~/.config/git/identity user.name  "Your Name"
        #   git config --file ~/.config/git/identity user.email "you@example.com"
        # (`git config --global` cannot be used: home-manager's ~/.config/git/config is a
        # read-only symlink into the Nix store.)
        includes = [
          { path = "${config.xdg.configHome}/git/identity"; }
        ];
        settings = {
          init.defaultBranch = "main";
          pull.rebase = true;
          push.autoSetupRemote = true;
          merge.conflictStyle = "zdiff3";
          diff.colorMoved = "default";
        };
      };

      # delta as git's pager + interactive diff filter (HM 26.11: standalone module;
      # the old programs.git.delta.* options were removed).
      programs.delta = {
        enable = true;
        enableGitIntegration = true;
        options = {
          navigate = true;
          line-numbers = true;
          side-by-side = false;
        };
      };

      programs.gh.enable = true;
    };
}
