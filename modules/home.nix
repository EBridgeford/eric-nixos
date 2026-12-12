{
  config,
  inputs,
  ...
}:
let
  inherit (config) meta;
  # Upstream static binary until nixpkgs ships ty >= 1.0.
  tySources = {
    x86_64-linux.url = "https://github.com/astral-sh/ty/releases/download/1.0.0/ty-x86_64-unknown-linux-musl.tar.gz";
    x86_64-linux.hash = "sha256-epNDWcanEV8OTKLDY0s4XsHvCHum1/B7hNLmqyJAqIQ=";
    aarch64-darwin.url = "https://github.com/astral-sh/ty/releases/download/1.0.0/ty-aarch64-apple-darwin.tar.gz";
    aarch64-darwin.hash = "sha256-Eo8RcE+WGbbbBSH4+EjojNsPF60NVbIDUaCou9VPvo0=";
  };
  # browse (https://github.com/anomalyco/browse): lets agents drive the real browser through an MCP
  # server plus a Chromium extension (force-installed in modules/services.nix). The binary from its npm
  # platform package, pinned; bump the version and both hashes (npm's dist.integrity) together.
  browseVersion = "0.4.0";
  browseSources = {
    x86_64-linux.url = "https://registry.npmjs.org/@opencode/browse-linux-x64-musl/-/browse-linux-x64-musl-${browseVersion}.tgz"; # static
    x86_64-linux.hash = "sha512-2bm46y0pymK0zWSeG+36edC1fR2XdtbpSe9eA5WnlQ/6adY0i/cZqQBke8wBGMdCEbiEZto6rjCUGOB0pmhtlg==";
    aarch64-darwin.url = "https://registry.npmjs.org/@opencode/browse-darwin-arm64/-/browse-darwin-arm64-${browseVersion}.tgz";
    aarch64-darwin.hash = "sha512-mRve/mC5Y1HORgX9TmyZB0nrfG5dlWQwRnmauxt4Ovpr7AcGg+wRPDLX8tCKLYu22tVI270r8XkSn/l6aUEVsA==";
  };
  # Crypt (https://github.com/anomalyco/crypt): local-first mail. Only `inboxctl` is packaged (Linux):
  # it is both the headless service (`inboxctl serve`) and the MCP server agents use (`inboxctl mcp`);
  # it never updates itself. Pinned from the signed stable feed
  # (https://anoma.ly/release/crypt/desktop/stable.json): its Ed25519-signed update-json lists this
  # deb's SHA-256. Bump version, url and hash together, from that feed.
  cryptVersion = "0.1.0";
  cryptDeb = {
    url = "https://anoma.ly/release/crypt/files/f17b0ffce6fb4dd3282ce1e9e1967a6331dc4745c97a60d9f12d1e550047603d/Crypt-linux-x64.deb";
    sha256 = "f17b0ffce6fb4dd3282ce1e9e1967a6331dc4745c97a60d9f12d1e550047603d";
  };
  # Agents may do anything with mail (read, draft, mark, star, archive, trash, labels) except send.
  # Eric sends, from Gmail or Fastmail, the drafts agents leave in the account's Drafts folder.
  #  1. The hard rule: accounts are added with `--read-only` and no SMTP, so Crypt has nothing to send
  #     with, whoever asks. Mailbox writes are then turned on (`inboxctl mail policy ACCOUNT`), which
  #     enables marking, filing and saving drafts on the server, never sending.
  #  2. opencode denies Crypt's send tools (its "send" tier: a send, a scheduled send, an
  #     unsubscribe), and running inboxctl from a shell, the way to add an outgoing server
  #     (`inboxctl mail smtp`).
  #  3. Crypt's own per-agent send/manage switches stay off (never `inboxctl agents allow`): that
  #     refuses sends through `run_command` and setup tools (accounts, servers, hooks) as well.
  cryptSendTools = [
    "send_draft"
    "send_later"
    "reschedule_send"
    "unsubscribe"
  ];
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
      plug = extraConfig: p: p // { inherit extraConfig; };
      ty =
        if lib.versionAtLeast pkgs.ty.version "1.0.0" then
          pkgs.ty
        else
          pkgs.stdenvNoCC.mkDerivation {
            pname = "ty";
            version = "1.0.0";
            src = pkgs.fetchurl tySources.${pkgs.stdenv.hostPlatform.system};
            installPhase = "install -Dm755 ty $out/bin/ty"; # flat binary at the archive root
            meta.mainProgram = "ty";
          };
      # Nix owns updates: browse's self-update is off (it would otherwise copy itself to ~/.local/bin).
      browse = pkgs.stdenvNoCC.mkDerivation {
        pname = "browse";
        version = browseVersion;
        src = pkgs.fetchurl browseSources.${pkgs.stdenv.hostPlatform.system};
        nativeBuildInputs = [ pkgs.makeWrapper ];
        installPhase = ''
          install -Dm755 bin/browse $out/libexec/browse
          makeWrapper $out/libexec/browse $out/bin/browse --set OPENCODE_BROWSER_AUTO_UPDATE off
        '';
        meta.mainProgram = "browse";
      };
      crypt = pkgs.stdenv.mkDerivation {
        pname = "crypt-inboxctl";
        version = cryptVersion;
        src = pkgs.fetchurl cryptDeb;
        nativeBuildInputs = [
          pkgs.dpkg
          pkgs.autoPatchelfHook
        ];
        buildInputs = [ pkgs.stdenv.cc.cc.lib ]; # libgcc_s; the rest is glibc
        # Only the service and its browser UI, as Crypt's own server installer takes them.
        unpackPhase = "dpkg-deb --fsys-tarfile $src | tar -x ./usr/bin/inboxctl ./usr/share/crypt/web";
        # The service finds the web UI at <exe>/../share/crypt/web, so no wrapper around the binary.
        installPhase = ''
          install -Dm755 usr/bin/inboxctl $out/bin/inboxctl
          mkdir -p $out/share/crypt
          cp -r usr/share/crypt/web $out/share/crypt/web
        '';
        dontStrip = true;
        meta.mainProgram = "inboxctl";
        meta.platforms = [ "x86_64-linux" ];
      };
    in
    {
      programs.bash.enable = true;
      programs.bash.historySize = 50000;
      programs.bash.historyFileSize = 50000;
      programs.bash.historyControl = [ "ignoredups" ];
      programs.bash.shellAliases.ll = "eza -l --git";
      programs.bash.shellAliases.la = "eza -la --git";
      programs.bash.shellAliases.rebuild = lib.mkDefault "nh os switch";
      programs.bash.shellAliases.update = lib.mkDefault "nh os switch --update";
      programs.atuin.enable = true;
      programs.yazi.enable = true;
      programs.yazi.settings.mgr.sort_by = "natural";
      programs.yazi.settings.mgr.linemode = "size_and_mtime";
      programs.starship.enable = true;
      programs.zoxide.enable = true;
      programs.fzf.enable = true;
      # atuin owns Ctrl-R; drop fzf's binding rather than rely on load order
      programs.fzf.historyWidget.bash.command = "";
      programs.eza.enable = true;
      programs.bat.enable = true;
      programs.btop.enable = true;
      programs.fastfetch.enable = true;
      programs.direnv.enable = true;
      programs.direnv.nix-direnv.enable = true;
      home.sessionVariables.EDITOR = "nvim";
      home.sessionVariables.VISUAL = "nvim";
      programs.git.enable = true;
      # name/email live in ~/.config/git/identity: HM's config is a read-only store symlink
      programs.git.includes = [ { path = "${config.xdg.configHome}/git/identity"; } ];
      programs.git.settings.init.defaultBranch = "main";
      programs.git.settings.pull.rebase = true;
      programs.git.settings.push.autoSetupRemote = true;
      programs.git.settings.merge.conflictStyle = "zdiff3";
      programs.git.settings.diff.colorMoved = "default";
      programs.delta.enable = true;
      programs.delta.enableGitIntegration = true;
      programs.delta.options.navigate = true;
      programs.delta.options.line-numbers = true;
      programs.delta.options.side-by-side = false;
      programs.gh.enable = true;
      programs.ghostty.enable = true;
      # ghostty is Linux-only; the Mac gets the cask-equivalent .app
      programs.ghostty.package =
        if pkgs.stdenv.hostPlatform.isDarwin then pkgs.ghostty-bin else pkgs.ghostty;
      programs.ghostty.settings = {
        window-padding-x = 8;
        window-padding-y = 8;
        confirm-close-surface = false;
      }
      // lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
        window-decoration = false;
        # Hyprland's SUPER+V sends Shift+Insert; paste the clipboard, not PRIMARY
        keybind = [ "shift+insert=paste_from_clipboard" ];
      }
      // lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
        macos-option-as-alt = true;
      };

      programs.tmux.enable = true;
      programs.tmux.keyMode = "vi";
      programs.tmux.mouse = true;
      programs.tmux.baseIndex = 1;
      programs.tmux.historyLimit = 50000;
      programs.tmux.terminal = "tmux-256color";
      programs.tmux.focusEvents = true;
      programs.tmux.clock24 = true;
      programs.tmux.sensibleOnTop = true;
      programs.tmux.disableConfirmationPrompt = true;
      programs.tmux.prefix = "C-a";
      programs.tmux.plugins = with pkgs.tmuxPlugins; [
        (plug "set -g @yank_selection 'clipboard'" yank)
        (plug "set -g @resurrect-strategy-nvim 'session'" resurrect)
        (plug "set -g @continuum-restore 'on'\nset -g @continuum-save-interval '15'\n" continuum)
        (plug "set -g @sessionx-bind 'o'" tmux-sessionx)
      ];
      # mkAfter: stylix also appends extraConfig and would otherwise win the status lines.
      programs.tmux.extraConfig = lib.mkAfter ''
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

      # programs.neovim stays off: it would write ~/.config/nvim/init.lua over the git checkout.
      home.packages =
        with pkgs;
        [
          # CLI tools
          ripgrep
          fd
          jq
          tree
          file
          unzip
          just
          lazygit
          # neovim toolchain + LSPs
          neovim # 0.12.x for vim.pack + nvim-treesitter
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
          cargo
          rustc
          rustfmt
          clippy
          nixd
          nixfmt
          # script runtimes (bun runs the opencode relay; python for ad-hoc scripts)
          bun
          python3
          uv # runs PEP 723 inline-metadata scripts (see opencode/AGENTS.md)
          # AI agents
          inputs.nixpkgs-master.legacyPackages.${stdenv.hostPlatform.system}.opencode
          inputs.nixpkgs-master.legacyPackages.${stdenv.hostPlatform.system}.opencode-desktop # same version as the CLI and service
          claude-code
          browse # agent browser MCP server + CLI; pair the extension once with `browse pair`
          # orch-wt: reusable worktree slots with warm cargo build dirs (see opencode/AGENTS.md)
          (writeShellScriptBin "orch-wt" (builtins.readFile ../opencode/bin/orch-wt))
          # orch-build: 3 machine-wide build lanes, each a systemd scope capped at 5 CPUs / half the RAM
          (writeShellScriptBin "orch-build" (builtins.readFile ../opencode/bin/orch-build))
        ]
        # treesitter needs a C compiler: gcc on Linux, Xcode CLT on macOS (never GNU cc on darwin)
        ++ lib.optionals stdenv.hostPlatform.isLinux [
          gcc
          crypt # inboxctl: add accounts (always --read-only), `service status`, `agents`
        ]
        # orch-build takes its lanes with `flock`; util-linux has it on NixOS, macOS doesn't
        ++ lib.optionals stdenv.hostPlatform.isDarwin [ flock ];

      # OpenCode orchestration: Fable orchestrator fanning out to DeepSeek workers (see opencode/).
      xdg.configFile."opencode/agents".source = ../opencode/agents;
      xdg.configFile."opencode/commands".source = ../opencode/commands;
      xdg.configFile."opencode/skills".source = ../opencode/skills;
      xdg.configFile."opencode/AGENTS.md".source = ../opencode/AGENTS.md;
      # Orchestration depends on these experimental flags and the DeepSeek `general` model, so they live
      # in the repo. service.json (port + password) stays unmanaged on purpose. The browse MCP server is
      # added here, not in the file: it needs the store path and this host's home (browse's own installer
      # writes the same entry, but can't edit this read-only file; never run `browse install`).
      # Crypt's MCP server and its no-sending rules (see cryptSendTools) are added here too.
      xdg.configFile."opencode/opencode.json".source =
        let
          base = lib.importJSON ../opencode/opencode.json;
          cryptMcp = lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
            mcp.servers.crypt = {
              type = "local";
              # Talks to the running crypt service; "opencode" is the client name `inboxctl agents` shows.
              command = [
                (lib.getExe crypt)
                "mcp"
                "--client"
                "opencode"
              ];
              cwd = config.home.homeDirectory;
              pool = true;
            };
            # Last match wins: allow every Crypt tool, then deny the ones that send. No inboxctl from
            # a shell (`inboxctl mail smtp` would give Crypt an outgoing server).
            permissions =
              (base.permissions or [ ])
              ++ [
                {
                  action = "shell";
                  resource = "*inboxctl*";
                  effect = "deny";
                }
                {
                  action = "crypt_*";
                  resource = "*";
                  effect = "allow";
                }
              ]
              ++ map (tool: {
                action = "crypt_${tool}";
                resource = "*";
                effect = "deny";
              }) cryptSendTools;
          };
        in
        (pkgs.formats.json { }).generate "opencode.json" (
          lib.foldl' lib.recursiveUpdate base [
            {
              mcp.servers.browse = {
                type = "local";
                command = [
                  (lib.getExe browse)
                  "mcp"
                ];
                cwd = config.home.homeDirectory; # one pooled server for every session
                pool = true;
              };
            }
            cryptMcp
          ]
        );

      # Crypt's service: the mail replica, sync, the browser UI on loopback and the endpoint
      # `inboxctl mcp` talks to. It starts with the graphical session, not at boot: account passwords
      # live in gnome-keyring, which unlocks at login. Remote access stays off (never `inboxctl remote on`).
      systemd.user.services.crypt = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
        Unit = {
          Description = "Crypt mail service";
          After = [ "graphical-session.target" ];
          PartOf = [ "graphical-session.target" ];
        };
        Service = {
          ExecStart = "${lib.getExe crypt} serve";
          Restart = "on-failure";
          RestartSec = 5;
        };
        Install.WantedBy = [ "graphical-session.target" ];
      };

      # uv on NixOS: always use uv-managed CPython. It runs via nix-ld (modules/system.nix),
      # so manylinux wheels (Pillow, numpy) find zlib/libstdc++ through NIX_LD_LIBRARY_PATH.
      # The nix python3 can't load those wheels ("libz.so.1: cannot open shared object").
      xdg.configFile."uv/uv.toml" = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
        text = ''
          python-preference = "only-managed"
        '';
      };

      # Rust links with mold on Linux: much faster and lighter on memory than GNU ld for big
      # debug/test binaries (parallel `cargo test` linkers once exhausted RAM on amd). mold-wrapped
      # goes through the nix ld-wrapper, so -L paths from a nix-shell (NIX_LDFLAGS) still resolve.
      # macOS keeps Apple's linker (ld-prime is already fast; mold doesn't target Mach-O).
      # Note: a RUSTFLAGS env var replaces these flags.
      home.file.".cargo/config.toml" = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
        text = ''
          [target.${pkgs.stdenv.hostPlatform.rust.rustcTarget}]
          rustflags = ["-C", "link-arg=-fuse-ld=mold", "-C", "link-arg=-B${pkgs.mold-wrapped}/bin"]

          # Intermediate build output (deps, incremental) goes to one directory per workspace path,
          # outside the hourly /home snapshots (~/.nosnap is its own btrfs subvolume, see system.nix).
          # Agent worktrees then never share stale artifacts, and deleted builds free space at once.
          [build]
          build-dir = "${config.home.homeDirectory}/.nosnap/cargo-build/{workspace-path-hash}"
        '';
      };

      home.activation.cloneNvimConfig = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        nvim_dir="${config.xdg.configHome}/nvim"
        if [ ! -e "$nvim_dir" ]; then
          run ${pkgs.git}/bin/git clone ${meta.nvimRepo} "$nvim_dir" \
            || echo "nvim config clone failed (offline?); run: git clone ${meta.nvimRepo} $nvim_dir"
        fi
      '';
    };
}
