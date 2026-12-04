{
  config,
  inputs,
  ...
}:
let
  inherit (config) meta;
  u = meta.darwinUsername;
  home = "/Users/${u}";
in
{
  flake.modules.darwin.macbook = { pkgs, ... }: {
    # Determinate Nix owns the daemon and /etc/nix, so nix-darwin must not write nix.conf.
    nix.enable = false;
    nixpkgs.hostPlatform = "aarch64-darwin";
    nixpkgs.config.allowUnfree = true; # claude-code
    time.timeZone = meta.timeZone;
    system.stateVersion = 7;
    system.primaryUser = u;

    imports = [
      inputs.home-manager.darwinModules.home-manager
    ]
    ++ [ inputs.nix-index-database.darwinModules.nix-index ];
    home-manager.useGlobalPkgs = true;
    home-manager.useUserPackages = true;
    home-manager.backupFileExtension = "hm-backup";

    # /bin/bash is 3.2; install a modern bash and run `chsh -s` once to use it.
    programs.bash.enable = true;
    environment.shells = [ pkgs.bashInteractive ];
    programs.nix-index-database.comma.enable = true;
    environment.systemPackages = with pkgs; [ nh ] ++ [ nvd ] ++ [ nix-output-monitor ] ++ [ git ];

    # Deliberately not in users.knownUsers: nix-darwin never creates or deletes this account.
    users.users.${u} = {
      name = u;
      inherit home;
      shell = pkgs.bashInteractive;
    };

    home-manager.users.${u} = {
      imports = [ config.flake.modules.homeManager.cli ];
      home.stateVersion = "26.11";
      programs.bash.shellAliases.rebuild = "nh darwin switch -H macbook";
      programs.bash.shellAliases.update = "nh darwin switch -H macbook --update";
      programs.bash.initExtra = ''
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
      programs.nh.enable = true;
      programs.nh.flake = "${home}/${meta.repoDir}";
      programs.nh.darwinFlake = "${home}/${meta.repoDir}";
      targets.darwin.copyApps.enable = true;
    };
  };

  flake.darwinConfigurations.macbook = inputs.nix-darwin.lib.darwinSystem {
    modules = [ config.flake.modules.darwin.macbook ];
  };
}
