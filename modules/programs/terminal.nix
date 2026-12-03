{
  flake.modules.homeManager.terminal =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      # pkgs.ghostty is Linux-only; on macOS the cask-equivalent is ghostty-bin
      # (the .app), which replaces the old Homebrew cask.
      isDarwin = pkgs.stdenv.hostPlatform.isDarwin;
    in
    {
      programs.ghostty = {
        enable = true;
        package = if isDarwin then pkgs.ghostty-bin else pkgs.ghostty;
        enableBashIntegration = true;
        settings = {
          # Colors, font-family and font-size come from the stylix target.
          window-padding-x = 8;
          window-padding-y = 8;
          confirm-close-surface = false;
        }
        # window-decoration = false kills native tabs/fullscreen on macOS.
        // lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
          window-decoration = false;
        }
        # Make Alt behave like the Linux keybinds (Alt+h/j/k/l etc).
        // lib.optionalAttrs isDarwin {
          macos-option-as-alt = true;
        };
      };

      programs.tmux = {
        enable = true;
        keyMode = "vi";
        mouse = true;
        baseIndex = 1;
        historyLimit = 50000;
        terminal = "tmux-256color";
        # C-a prefix; HM also emits "bind C-a send-prefix" so C-a C-a passes
        # the prefix through to the application.
        prefix = "C-a";
        plugins = with pkgs.tmuxPlugins; [ yank ];
        # lib.mkAfter (not plain extraConfig): stylix also writes extraConfig
        # with its "source-file .../base16-kanagawa.conf", which sets
        # status-left/status-left-length/status-right. Same-priority lines keep
        # module order, so a plain block loses; mkAfter puts ours last and the
        # Kanagawa colors still apply since our lines only set status text.
        extraConfig = lib.mkAfter ''
          set -g focus-events on
          set -ag terminal-overrides ",xterm-ghostty:RGB"
          set -g renumber-windows on
          set -g status-position top
          set -g status-left-length 60
          set -g status-left "#{pane_current_path} "
          bind r source-file ${config.xdg.configHome}/tmux/tmux.conf \; display "tmux config reloaded"
          bind -r ^ last-window
          bind -r h select-pane -L
          bind -r j select-pane -D
          bind -r k select-pane -U
          bind -r l select-pane -R
          bind '"' split-window -v -c "#{pane_current_path}"
          bind %   split-window -h -c "#{pane_current_path}"
        '';
      };
    };
}
