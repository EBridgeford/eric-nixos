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
      # Same OpenCode as modules/home.nix, so client and server match.
      inherit (inputs.self.packages.${pkgs.stdenv.hostPlatform.system}) opencode;
    in
    {
      imports = [
        inputs.home-manager.darwinModules.home-manager
        inputs.nix-index-database.darwinModules.nix-index
      ];

      # Determinate Nix owns the daemon and /etc/nix, so nix-darwin must not write nix.conf.
      nix.enable = false;
      nixpkgs.hostPlatform = "aarch64-darwin";
      nixpkgs.config.allowUnfree = true; # claude-code
      time.timeZone = meta.timeZone;
      system.stateVersion = 7;
      system.primaryUser = u;
      home-manager = {
        useGlobalPkgs = true;
        useUserPackages = true;
        backupFileExtension = "hm-backup";
      };
      # nix-darwin writes an empty /etc/pam.d/sudo_local by default; macOS blocks that path over SSH.
      security.pam.services.sudo_local.enable = false;

      # /bin/bash is 3.2; install a modern bash and run `chsh -s` once to use it.
      programs.bash.enable = true;
      environment.shells = [ pkgs.bashInteractive ];
      environment.systemPackages = with pkgs; [
        nh
        nvd
        nix-output-monitor
        git
      ];
      programs.nix-index-database.comma.enable = true;

      # Deliberately not in users.knownUsers: nix-darwin never creates or deletes this account.
      users.users.${u} = {
        name = u;
        inherit home;
        shell = pkgs.bashInteractive;
      };

      home-manager.users.${u} = {
        imports = [ config.flake.modules.homeManager.cli ];
        home.stateVersion = "26.11";
        # The preview Rust client, and the build of it under test (modules/opencode.nix), as on amd.
        opencode.native = {
          enable = true;
          test.enable = true;
        };
        programs.bash = {
          shellAliases = {
            rebuild = "nh darwin switch -H macbook";
            update = "nh darwin switch -H macbook --update";
          };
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
        programs.nh = {
          enable = true;
          flake = "${home}/${meta.repoDir}";
          darwinFlake = "${home}/${meta.repoDir}";
        };
        targets.darwin.copyApps.enable = true;

        # The OpenCode service every `opencode` client discovers (the Mac twin of services.nix's systemd unit).
        # A gui-domain LaunchAgent: agents get the login session's SSH agent and keychain. home-manager reloads
        # it when the store path changes, keeping server and CLI on one version.
        launchd.agents.opencode = {
          enable = true;
          config = {
            ProgramArguments = [
              "${opencode}/bin/opencode"
              "serve"
              "--service"
            ];
            RunAtLoad = true;
            KeepAlive = true;
            WorkingDirectory = home;
            # launchd's default PATH lacks Nix and brew; mirror the shell's order.
            EnvironmentVariables = {
              PATH = builtins.concatStringsSep ":" [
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
              OPENCODE_CLAUDE_PATH = "${pkgs.claude-code}/bin/claude";
              # nixpkgs' claude-code sets CLAUDE_CODE_CERT_STORE=system, which on darwin trusts only Apple's
              # code-signing roots, so every API call fails. Launchd agents don't inherit NIX_SSL_CERT_FILE,
              # so use Claude Code's upstream default. NixOS/nixpkgs#596917.
              CLAUDE_CODE_CERT_STORE = "bundled,system";
            };
            StandardOutPath = "${home}/Library/Logs/opencode.log";
            StandardErrorPath = "${home}/Library/Logs/opencode.log";
          };
        };
        # kache's daemon, the Mac twin of kache.service in services.nix: started at login, never by a build.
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
