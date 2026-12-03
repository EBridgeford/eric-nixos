# tmux: C-a prefix, vi keys, OSC52 clipboard through Ghostty, resurrect/continuum
# and sessionx.
{
  flake.modules.homeManager.tmux =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      programs.tmux = {
        enable = true;
        keyMode = "vi";
        mouse = true;
        baseIndex = 1;
        historyLimit = 50000;
        terminal = "tmux-256color";
        escapeTime = 10;
        focusEvents = true;
        clock24 = true;
        # Load sensible.tmux ahead of extraConfig so our binds win.
        sensibleOnTop = true;
        disableConfirmationPrompt = true;
        # C-a prefix; HM also emits "bind C-a send-prefix" so C-a C-a passes
        # the prefix through to the application.
        prefix = "C-a";

        plugins = with pkgs.tmuxPlugins; [
          {
            plugin = yank;
            extraConfig = "set -g @yank_selection 'clipboard'";
          }
          {
            plugin = resurrect;
            extraConfig = "set -g @resurrect-strategy-nvim 'session'";
          }
          # continuum must come after resurrect (it wraps its save/restore hooks).
          {
            plugin = continuum;
            extraConfig = ''
              set -g @continuum-restore 'on'
              set -g @continuum-save-interval '15'
            '';
          }
          {
            plugin = tmux-sessionx;
            extraConfig = "set -g @sessionx-bind 'o'";
          }
          # No vim-tmux-navigator: the nvim config has no matching plugin, so
          # C-h/j/k/l would be swallowed by tmux with no way to reach nvim splits.
        ];

        # lib.mkAfter (not plain extraConfig): stylix also writes extraConfig
        # with its "source-file .../base16-kanagawa.conf", which sets
        # status-left/status-left-length/status-right. Same-priority lines keep
        # module order, so a plain block loses; mkAfter puts ours last and the
        # Kanagawa colors still apply since our lines only set status text.
        extraConfig = lib.mkAfter ''
          set -g renumber-windows on
          set -g status-position top
          set -g status-left-length 60
          set -g status-left "#{pane_current_path} "

          # OSC52: let Ghostty own the clipboard instead of the tmux buffer.
          set -g set-clipboard on
          set -as terminal-features ',xterm-ghostty:clipboard,extkeys'
          set -ag terminal-overrides ',xterm-ghostty:RGB'
          set -s extended-keys on
          set -g allow-passthrough on

          # Splits open in the current pane's directory; | and - as aliases.
          bind '"' split-window -v -c "#{pane_current_path}"
          bind %   split-window -h -c "#{pane_current_path}"
          bind '|' split-window -h -c "#{pane_current_path}"
          bind -   split-window -v -c "#{pane_current_path}"
          bind c   new-window -c "#{pane_current_path}"

          # vi-style pane navigation; uppercase resizes by 5 cells.
          # -r lets the key repeat without pressing the prefix again.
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

          # vi-style selection in copy mode.
          bind -T copy-mode-vi v   send-keys -X begin-selection
          bind -T copy-mode-vi C-v send-keys -X rectangle-toggle
          bind -T copy-mode-vi y   send-keys -X copy-selection-and-cancel
        '';
      };
    };
}
