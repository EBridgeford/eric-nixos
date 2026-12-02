{
  config,
  ...
}:
let
  inherit (config) meta;
in
{
  flake.modules.homeManager.git =
    _:
    {
      programs.git = {
        enable = true;
        settings = {
          user.name = meta.fullName;
          user.email = meta.email;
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
