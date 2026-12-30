{
  config,
  inputs,
  ...
}:
let
  inherit (config) meta;
  # browse (https://github.com/anomalyco/browse): an MCP server and Chromium extension that let agents drive
  # the real browser (extension force-installed in modules/services.nix). The npm binaries are fixed pins in
  # .tack/pins.toml (one per platform, following the registry package metadata); tack update bumps them.
in
{
  flake.modules.homeManager.cli =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (pkgs.stdenv.hostPlatform) isLinux isDarwin;
      # Tmux plugin with its own config snippet.
      plug = extraConfig: p: p // { inherit extraConfig; };
      # Two Git identities, split by directory: repositories under ~/work (the main checkout's location, so
      # their worktrees in ~/.nosnap/worktrees follow it) are work; everything else is personal. Each has its
      # own GitHub SSH key and host alias (programs.ssh), and git-identity-guard refuses a commit or push that crosses them.
      ids = {
        personal = {
          name = "EBridgeford";
          email = "9168103+EBridgeford@users.noreply.github.com";
          sshHost = "github.com";
          key = "${config.home.homeDirectory}/.ssh/id_ed25519";
        };
        work = {
          # user.name and user.email, in a file of this machine's own: this repository is public (README, "Identity").
          identity = "${config.home.homeDirectory}/.config/git/work-identity";
          sshHost = "github-work";
          key = "${config.home.homeDirectory}/.ssh/id_work";
          root = "${config.home.homeDirectory}/work";
        };
      };
      gitIdentityGuard = pkgs.writeShellApplication {
        name = "git-identity-guard";
        runtimeInputs = [
          pkgs.git
          pkgs.gawk
          pkgs.coreutils
        ];
        runtimeEnv = {
          GIT_PERSONAL_EMAIL = ids.personal.email;
          GIT_PERSONAL_HOST = ids.personal.sshHost;
          GIT_WORK_IDENTITY = ids.work.identity;
          GIT_WORK_HOST = ids.work.sshHost;
          GIT_WORK_ROOT = ids.work.root;
        };
        text = builtins.readFile ./scripts/git-identity-guard.sh;
      };
      # Nix owns updates: browse's self-update is off (it would copy itself to ~/.local/bin).
      browsePin =
        {
          x86_64-linux = inputs._meta.browse_linux;
          aarch64-darwin = inputs._meta.browse_darwin;
        }
        .${pkgs.stdenv.hostPlatform.system};
      browseSrc =
        {
          x86_64-linux = inputs.browse_linux;
          aarch64-darwin = inputs.browse_darwin;
        }
        .${pkgs.stdenv.hostPlatform.system};
      browse = pkgs.stdenvNoCC.mkDerivation {
        pname = "browse";
        inherit (browsePin) version;
        src = browseSrc;
        nativeBuildInputs = [ pkgs.makeWrapper ];
        installPhase = ''
          install -Dm755 bin/browse $out/libexec/browse
          makeWrapper $out/libexec/browse $out/bin/browse --set OPENCODE_BROWSER_AUTO_UPDATE off
        '';
        meta.mainProgram = "browse";
      };
      # update: move the pins, build, then switch. A failed update or build puts .tack back as it was.
      nh = if isDarwin then "nh darwin" else "nh os";
      hostFlag = lib.optionalString isDarwin "-H macbook";
      update = pkgs.writeShellApplication {
        name = "update";
        runtimeInputs = [
          pkgs.gh
          pkgs.nh
          pkgs.tack
        ];
        text = ''
          repo=$HOME/${meta.repoDir}
          export TACK_DIR=$repo/.tack
          # Anonymous GitHub API calls run out quickly; tack reads GH_TOKEN.
          if [ -z "''${GH_TOKEN:-}" ] && token=$(gh auth token 2>/dev/null); then export GH_TOKEN=$token; fi
          tmp=$(mktemp -d)
          trap 'rm -rf "$tmp"' EXIT
          cp -a "$TACK_DIR" "$tmp/tack"
          if ! { tack update && ${nh} build ${hostFlag} -o "$tmp/system" "$repo"; }; then
            cp -a "$tmp/tack/." "$TACK_DIR/"
            echo "update failed; .tack is back as it was" >&2
            exit 1
          fi
          # Frozen pins stay put; show whether they have something newer.
          tack look opencode forge sap blood-linux || true
          ${nh} switch ${hostFlag} "$repo"
        '';
      };
    in
    {
      assertions = [
        {
          assertion = inputs._meta.browse_linux.version == inputs._meta.browse_darwin.version;
          message = "browse pins drifted: browse_linux is ${inputs._meta.browse_linux.version}, browse_darwin is ${inputs._meta.browse_darwin.version}; run tack update browse_linux browse_darwin";
        }
      ];
      programs = {
        bash = {
          enable = true;
          historySize = 50000;
          historyFileSize = 50000;
          historyControl = [ "ignoredups" ];
          shellAliases = {
            ll = "eza -l --git";
            la = "eza -la --git";
            rebuild = lib.mkDefault "nh os switch";
          };
        };
        atuin.enable = true;
        yazi = {
          enable = true;
          settings.mgr = {
            sort_by = "natural";
            linemode = "size_and_mtime";
          };
        };
        starship.enable = true;
        zoxide.enable = true;
        # atuin owns Ctrl-R; drop fzf's binding rather than rely on load order
        fzf.enable = true;
        fzf.historyWidget.bash.command = "";
        eza.enable = true;
        bat.enable = true;
        btop.enable = true;
        fastfetch.enable = true;
        # Runs PEP 723 inline-metadata scripts (opencode/AGENTS.md). On NixOS it uses uv-managed CPython, which loads
        # manylinux wheels through nix-ld (system.nix); the cache is outside the snapshots, and venvs are reflink copies.
        uv = {
          enable = true;
          settings = lib.mkIf isLinux {
            python-preference = "only-managed";
            cache-dir = "${config.home.homeDirectory}/.nosnap/uv";
            link-mode = "clone";
          };
        };
        direnv.enable = true;
        git = {
          enable = true;
          # Under ~/work: the work identity, and GitHub URLs go through the work key's host alias, so the
          # usual git@github.com:/https://github.com/ URLs reach GitHub as the work account.
          includes = [
            {
              condition = "gitdir:${ids.work.root}/";
              path = ids.work.identity;
            }
            {
              condition = "gitdir:${ids.work.root}/";
              contents = {
                url."git@${ids.work.sshHost}:".insteadOf = [
                  "git@github.com:"
                  "https://github.com/"
                ];
              };
            }
          ];
          settings = {
            # The personal identity, everywhere outside ~/work. useConfigOnly: Git never guesses one from the
            # host. git-identity-guard refuses a commit whose author or committer email is not the one for the
            # repository's directory (that is how -c user.email=…, --author and GIT_AUTHOR_* overrides are
            # caught), and a push that carries such commits or goes through the other account's SSH host.
            # Config-defined hooks run alongside a repository's own hooks.
            user = {
              inherit (ids.personal) name email;
              useConfigOnly = true;
            };
            # Personal pushes to an https://github.com/ remote go over SSH with the personal key, not through
            # whichever gh account is active. (Under ~/work, insteadOf above already sends them to the work key.)
            url."git@github.com:".pushInsteadOf = "https://github.com/";
            hook.identity-commit = {
              command = "${lib.getExe gitIdentityGuard} commit";
              event = [
                "pre-commit"
                "pre-merge-commit"
              ];
            };
            hook.identity-push = {
              command = "${lib.getExe gitIdentityGuard} push";
              event = "pre-push";
            };
            init.defaultBranch = "main";
            pull.rebase = true;
            push.autoSetupRemote = true;
            merge.conflictStyle = "zdiff3";
            # Replay a conflict's recorded resolution when the same conflict comes back on a later rebase.
            rerere.enabled = true;
            diff.colorMoved = "default";
          };
        };
        delta = {
          enable = true;
          enableGitIntegration = true;
          options = {
            navigate = true;
            line-numbers = true;
            side-by-side = false;
          };
        };
        gh.enable = true;
        # One GitHub key per account (modules/home.nix `ids`). IdentitiesOnly: ssh offers only the host's own
        # key, never everything in the agent; GitHub logs in as the owner of the first key it accepts, so an
        # offered personal key would push work as the personal account. Linux only for now: the Mac's keys
        # are not set up for this.
        ssh = lib.mkIf isLinux {
          enable = true;
          enableDefaultConfig = false;
          settings = {
            "github.com" = {
              IdentityFile = ids.personal.key;
              IdentitiesOnly = true;
            };
            ${ids.work.sshHost} = {
              HostName = "github.com";
              User = "git";
              IdentityFile = ids.work.key;
              IdentitiesOnly = true;
            };
          };
        };
        ghostty = {
          enable = true;
          # ghostty is Linux-only; the Mac gets the cask-equivalent .app
          package = if isDarwin then pkgs.ghostty-bin else pkgs.ghostty;
          settings = {
            window-padding-x = 12;
            window-padding-y = 12;
            window-padding-balance = true;
            cursor-style = "block";
            cursor-style-blink = false;
            # shell integration otherwise switches the cursor to a bar at the prompt
            shell-integration-features = "no-cursor";
            confirm-close-surface = false;
          }
          // lib.optionalAttrs isLinux {
            window-decoration = false;
            # Super+V sends Shift+Insert through wtype; paste the clipboard, not PRIMARY
            keybind = [ "shift+insert=paste_from_clipboard" ];
          }
          // lib.optionalAttrs isDarwin { macos-option-as-alt = true; };
        };
        tmux = {
          enable = true;
          keyMode = "vi";
          mouse = true;
          baseIndex = 1;
          historyLimit = 50000;
          terminal = "tmux-256color";
          focusEvents = true;
          clock24 = true;
          sensibleOnTop = true;
          disableConfirmationPrompt = true;
          prefix = "C-a";
          plugins = with pkgs.tmuxPlugins; [
            (plug "set -g @yank_selection 'clipboard'" yank)
            (plug "set -g @resurrect-strategy-nvim 'session'" resurrect)
            (plug "set -g @continuum-restore 'on'\nset -g @continuum-save-interval '15'\n" continuum)
            (plug "set -g @sessionx-bind 'o'" tmux-sessionx)
          ];
          # mkAfter: stylix also appends extraConfig and would otherwise win the status lines.
          extraConfig = lib.mkAfter ''
            set -g renumber-windows on
            set -g status-position top
            set -g status-left-length 60
            set -g status-left "#{pane_current_path} "

            set -g set-clipboard on
            set -as terminal-features ',xterm-ghostty:clipboard,extkeys'
            set -ag terminal-overrides ',xterm-ghostty:RGB'
            set -s extended-keys on
            set -g allow-passthrough on

            bind '"' split-window -v -c "#{pane_current_path}"
            bind %   split-window -h -c "#{pane_current_path}"
            bind '|' split-window -h -c "#{pane_current_path}"
            bind -   split-window -v -c "#{pane_current_path}"
            bind c   new-window -c "#{pane_current_path}"

            bind -r ^ last-window
            bind -r h select-pane -L
            bind -r j select-pane -D
            bind -r k select-pane -U
            bind -r l select-pane -R
            bind -r H resize-pane -L 5
            bind -r J resize-pane -D 5
            bind -r K resize-pane -U 5
            bind -r L resize-pane -R 5

            bind r source-file ${config.xdg.configHome}/tmux/tmux.conf \; display "tmux config reloaded"

            bind -T copy-mode-vi v   send-keys -X begin-selection
            bind -T copy-mode-vi C-v send-keys -X rectangle-toggle
            bind -T copy-mode-vi y   send-keys -X copy-selection-and-cancel
          '';
        };
      };

      home = {
        sessionVariables = {
          EDITOR = "nvim";
          VISUAL = "nvim";
        };

        # programs.neovim stays off: it would write ~/.config/nvim/init.lua over the git checkout.
        packages =
          with pkgs;
          [
            ripgrep
            fd
            jq
            tree
            file
            unzip
            just
            lazygit
            # nvim 0.13, the input pins in .tack and claude-code come from nixpkgs master via the flake's overlay
            neovim
            tack
            update
            tree-sitter
            gnumake
            curl
            gnutar
            ty
            ruff
            rust-analyzer
            lua-language-server
            bash-language-server
            shellcheck
            shfmt
            # Plain cargo, the fallback: Rust builds and tests go through forge (modules/forge.nix).
            cargo
            rustc
            rustfmt
            clippy
            nixd
            nixfmt
            bun
            python3
            claude-code
            browse # agent browser MCP server + CLI; pair the extension once with `browse pair`
          ]
          # treesitter needs a C compiler: gcc on Linux, Xcode CLT on macOS (never GNU cc on darwin)
          ++ lib.optionals isLinux [ gcc ];

        activation.cloneNvimConfig = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
          nvim_dir="${config.xdg.configHome}/nvim"
          if [ ! -e "$nvim_dir" ]; then
            run ${pkgs.git}/bin/git clone ${meta.nvimRepo} "$nvim_dir" \
              || echo "nvim config clone failed (offline?); run: git clone ${meta.nvimRepo} $nvim_dir"
          fi
        '';

        file = {
          # Bun's cache lives outside the hourly snapshots, next to uv's. Bun copies rather than hardlinks
          # (hardlinks can't cross into ~/.nosnap); btrfs turns the copies into reflink clones.
          ".bunfig.toml" = lib.mkIf isLinux {
            text = ''
              [install.cache]
              dir = "${config.home.homeDirectory}/.nosnap/bun"
            '';
          };
        };
      };

      # From here, not ../opencode/opencode.json: it needs this store path and home. Never run `browse install`.
      opencode.settings.mcp.servers.browse = {
        type = "local";
        command = [
          (lib.getExe browse)
          "mcp"
        ];
        cwd = config.home.homeDirectory; # one pooled server for every session
        pool = true;
      };
    };
}
