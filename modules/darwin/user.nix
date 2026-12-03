# The Mac's existing login account. nix-darwin installs only the shell and the
# home-manager files: the account is deliberately not in users.knownUsers, so
# nix-darwin never creates, renames or deletes it. Run `chsh -s` once so the
# login shell actually becomes the nix bash (nix-darwin only registers it in
# /etc/shells).
{ config, ... }:
let
  inherit (config) meta;
  hm = config.flake.modules.homeManager;
  u = meta.darwinUsername;
  home = "/Users/${u}";
in
{
  flake.modules.darwin.user =
    { pkgs, ... }:
    {
      system.primaryUser = u;

      users.users.${u} = {
        name = u;
        inherit home;
        shell = pkgs.bashInteractive;
      };

      home-manager.users.${u} = {
        imports = [ hm.cli ];

        # HM is first installed with 26.11 on both machines.
        home.stateVersion = "26.11";

        programs.bash = {
          # More specific than the mkDefault aliases in the shared shell aspect.
          shellAliases = {
            rebuild = "nh darwin switch -H macbook";
            update = "nh darwin switch -H macbook --update";
          };

          # initExtra lands in .bashrc, which .bash_profile sources, so this
          # runs for login and interactive shells after HM/nix-darwin PATH setup.
          initExtra = ''
            # Rebuild PATH without our optional dirs or Homebrew, then append
            # each exactly once. Nested shells therefore cannot accumulate
            # duplicates, and Nix's tmux/ty/gh/btop/just/jq win over brew's.
            _new_path=
            _old_path=":$PATH:"
            while [[ -n "$_old_path" ]]; do
              _entry="''${_old_path%%:*}"
              _old_path="''${_old_path#*:}"
              case "$_entry" in
                "" | /opt/homebrew/bin | /opt/homebrew/sbin | "$HOME/.local/bin" | "$HOME/.cargo/bin" | "$HOME/Library/Application Support/Coursier/bin") ;;
                *) _new_path="''${_new_path:+$_new_path:}$_entry" ;;
              esac
            done
            PATH="$_new_path"
            unset _old_path _new_path _entry

            for _dir in "$HOME/.local/bin" "$HOME/.cargo/bin" "$HOME/Library/Application Support/Coursier/bin"; do
              [[ -d "$_dir" ]] && PATH="$PATH:$_dir"
            done
            PATH="$PATH:/opt/homebrew/bin:/opt/homebrew/sbin"
            unset _dir

            # No brew shellenv: it would put brew back in front and also export
            # MANPATH/INFOPATH. The prefix is all we need.
            export HOMEBREW_PREFIX=/opt/homebrew
            export PATH
          '';
        };

        # NH_DARWIN_FLAKE is what `nh darwin` reads; flake sets NH_FLAKE too.
        programs.nh = {
          enable = true;
          flake = "${home}/${meta.repoDir}";
          darwinFlake = "${home}/${meta.repoDir}";
        };

        # Ghostty.app is in home.packages; copy it into ~/Applications/Home
        # Manager Apps so Spotlight can launch it (default for 26.11, explicit
        # so a stateVersion bump cannot silently change it).
        targets.darwin.copyApps.enable = true;
      };
    };
}
