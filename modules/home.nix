{
  config,
  inputs,
  ...
}:
let
  inherit (config) meta;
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
        window-padding-balance = true;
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
          # nvim 0.13 is only on nixpkgs master (nixos-26.11 stays on 0.12.x)
          inputs.nixpkgs-master.legacyPackages.${stdenv.hostPlatform.system}.neovim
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
          # script runtimes (bun for JS/TS scripts and tests; python for ad-hoc scripts)
          bun
          python3
          uv # runs PEP 723 inline-metadata scripts (see opencode/AGENTS.md)
          # AI agents
          inputs.nixpkgs-master.legacyPackages.${stdenv.hostPlatform.system}.opencode
          inputs.nixpkgs-master.legacyPackages.${stdenv.hostPlatform.system}.opencode-desktop # same version as the CLI and service
          claude-code
          browse # agent browser MCP server + CLI; pair the extension once with `browse pair`
          # kache: content-addressed Rust build cache shared by every checkout and worktree. Cargo
          # reaches it through build.rustc-wrapper below; its daemon (kache.service in services.nix,
          # launchd agent in darwin.nix) runs and paces the compiles.
          kache
        ]
        # treesitter needs a C compiler: gcc on Linux, Xcode CLT on macOS (never GNU cc on darwin)
        ++ lib.optionals stdenv.hostPlatform.isLinux [
          gcc
        ];

      # browse's MCP server goes into opencode.json from here, not from ../opencode/opencode.json: it
      # needs the store path and this host's home (browse's own installer writes the same entry, but
      # can't edit this read-only file; never run `browse install`).
      opencode.settings.mcp.servers.browse = {
        type = "local";
        command = [
          (lib.getExe browse)
          "mcp"
        ];
        cwd = config.home.homeDirectory; # one pooled server for every session
        pool = true;
      };

      # uv on NixOS: always use uv-managed CPython. It runs via nix-ld (modules/system.nix),
      # so manylinux wheels (Pillow, numpy) find zlib/libstdc++ through NIX_LD_LIBRARY_PATH.
      # The nix python3 can't load those wheels ("libz.so.1: cannot open shared object").
      # The cache lives outside the hourly /home snapshots, and every checkout's .venv gets reflink
      # clones of it: private files that share blocks. Hardlinks, uv's Linux default, can't cross
      # into the ~/.nosnap subvolume and would let an edit in one venv change the cache.
      xdg.configFile."uv/uv.toml" = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
        text = ''
          python-preference = "only-managed"
          cache-dir = "${config.home.homeDirectory}/.nosnap/uv"
          link-mode = "clone"
        '';
      };

      # Bun's package cache lives outside the hourly /home snapshots, next to uv's. Installs into a
      # project's node_modules can't hardlink across into the ~/.nosnap subvolume, so Bun copies,
      # which btrfs turns into reflink clones (shared blocks, no extra space).
      home.file.".bunfig.toml" = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
        text = ''
          [install.cache]
          dir = "${config.home.homeDirectory}/.nosnap/bun"
        '';
      };

      # Cargo on every host: compiles go through kache (build.rustc-wrapper). On Linux, Rust links
      # with mold: much faster and lighter on memory than GNU ld for big debug/test binaries (parallel
      # `cargo test` linkers once exhausted RAM on amd). pkgs.mold is the wrapped mold: it goes
      # through the nix ld-wrapper, so -L paths from a nix-shell (NIX_LDFLAGS) still resolve. macOS
      # keeps Apple's linker (ld-prime is already fast; mold doesn't target Mach-O). Note: a
      # RUSTFLAGS env var replaces these flags.
      home.file.".cargo/config.toml".text = ''
        [build]
        rustc-wrapper = "${lib.getExe pkgs.kache}"
      ''
      + lib.optionalString pkgs.stdenv.hostPlatform.isLinux ''
        # Intermediate build output (deps, incremental) goes to one directory per workspace path,
        # outside the hourly /home snapshots (~/.nosnap is its own btrfs subvolume, see system.nix).
        build-dir = "${config.home.homeDirectory}/.nosnap/cargo-build/{workspace-path-hash}"

        [target.${pkgs.stdenv.hostPlatform.rust.rustcTarget}]
        rustflags = ["-C", "link-arg=-fuse-ld=mold", "-C", "link-arg=-B${pkgs.mold}/bin"]
      '';

      # kache reads ~/.config/kache/config.toml, client and daemon alike, so the store location is
      # bound once here. Local only: no remote, no planner. Everything else is kache's default: new
      # worktrees get dependencies seeded from the cache, and edited crates keep managed incremental
      # state that a new worktree can import from another checkout.
      xdg.configFile."kache/config.toml".source = (pkgs.formats.toml { }).generate "kache-config.toml" {
        cache = {
          local_only = true;
          local_max_size = "100GiB";
        }
        // lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
          # Same btrfs filesystem as the build dirs, so restores are reflink clones; outside snapshots.
          local_store = "${config.home.homeDirectory}/.nosnap/kache";
        };
      };

      # Test binaries wait for slots in kache's scheduler instead of each starting a thread per CPU
      # (kache's documented setting, which `kache init` puts in the shell startup file).
      home.sessionVariables."CARGO_TARGET_${
        lib.toUpper (builtins.replaceStrings [ "-" ] [ "_" ] pkgs.stdenv.hostPlatform.rust.rustcTarget)
      }_RUNNER" =
        "kache test-runner";

      home.activation.cloneNvimConfig = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        nvim_dir="${config.xdg.configHome}/nvim"
        if [ ! -e "$nvim_dir" ]; then
          run ${pkgs.git}/bin/git clone ${meta.nvimRepo} "$nvim_dir" \
            || echo "nvim config clone failed (offline?); run: git clone ${meta.nvimRepo} $nvim_dir"
        fi
      '';
    };
}
