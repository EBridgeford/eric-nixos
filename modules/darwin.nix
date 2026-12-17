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
  flake.modules.darwin.macbook =
    { pkgs, ... }:
    let
      # Same nixpkgs-master OpenCode as modules/home.nix, so client and server match.
      master = inputs.nixpkgs-master.legacyPackages.${pkgs.stdenv.hostPlatform.system};
    in
    {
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
      # nix-darwin writes an empty /etc/pam.d/sudo_local by default; macOS blocks that path over SSH.
      security.pam.services.sudo_local.enable = false;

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

        # The OpenCode background service every `opencode` client discovers. Two files: the running
        # server's registration (url, pid) in ~/.local/state/opencode/service.json, which is what a
        # client reads, and its private configuration (port, password) in ~/.config/opencode/service.json.
        # The Mac twin of the systemd user unit in services.nix.
        # A gui-domain LaunchAgent, so agents get the login session's SSH agent and keychain.
        # home-manager reloads it whenever the plist (i.e. the store path) changes, keeping server
        # and CLI on one version. RunAtLoad + KeepAlive: started at login, restarted if it exits.
        launchd.agents.opencode = {
          enable = true;
          config = {
            ProgramArguments = [
              "${master.opencode}/bin/opencode"
              "serve"
              "--service"
            ];
            RunAtLoad = true;
            KeepAlive = true;
            WorkingDirectory = home;
            # launchd's default PATH is /usr/bin:/bin:/usr/sbin:/sbin; mirror the shell's order (Nix first, brew last).
            EnvironmentVariables.PATH = builtins.concatStringsSep ":" [
              "/etc/profiles/per-user/${u}/bin"
              "/run/current-system/sw/bin"
              "/nix/var/nix/profiles/default/bin"
              "/usr/local/bin"
              "/usr/bin"
              "/bin"
              "/usr/sbin"
              "/sbin"
              "${home}/.local/bin"
              "${home}/.cargo/bin"
              "/opt/homebrew/bin"
              "/opt/homebrew/sbin"
            ];
            # OpenCode's Claude provider uses the Nix claude-code (same package as home.packages), not ~/.local/bin/claude.
            EnvironmentVariables.OPENCODE_CLAUDE_PATH = "${pkgs.claude-code}/bin/claude";
            # nixpkgs' claude-code wrapper sets CLAUDE_CODE_CERT_STORE=system, and on darwin Bun's
            # "system" store is only the login keychain's Apple code-signing roots. With no public
            # roots, every API call fails with UNABLE_TO_GET_ISSUER_CERT_LOCALLY. Interactive shells
            # survive because NIX_SSL_CERT_FILE is inherited, but launchd agents get only the plist
            # environment. "bundled,system" is Claude Code's upstream default. NixOS/nixpkgs#596917.
            EnvironmentVariables.CLAUDE_CODE_CERT_STORE = "bundled,system";
            StandardOutPath = "${home}/Library/Logs/opencode.log";
            StandardErrorPath = "${home}/Library/Logs/opencode.log";
          };
        };
        # kache's daemon (configured in modules/home.nix), the Mac twin of kache.service in
        # services.nix: started at login, never by a build.
        launchd.agents.kache = {
          enable = true;
          config = {
            ProgramArguments = [
              "${pkgs.kache}/bin/kache"
              "daemon"
              "run"
            ];
            RunAtLoad = true;
            KeepAlive.SuccessfulExit = false;
            StandardOutPath = "${home}/Library/Logs/kache.log";
            StandardErrorPath = "${home}/Library/Logs/kache.log";
          };
        };
      };
    };

  flake.darwinConfigurations.macbook = inputs.nix-darwin.lib.darwinSystem {
    modules = [ config.flake.modules.darwin.macbook ];
  };
}
