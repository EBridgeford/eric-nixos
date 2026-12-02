{
  flake.modules.homeManager.terminal =
    { pkgs, ... }:
    {
      programs.ghostty = {
        enable = true;
        enableZshIntegration = true;
        settings = {
          theme = "Kanagawa Wave"; # matches the kanagawa colorscheme in the nvim config
          font-family = "JetBrainsMono Nerd Font";
          font-size = 12;
          window-padding-x = 8;
          window-padding-y = 8;
          window-decoration = false;
          confirm-close-surface = false;
        };
      };

      programs.tmux = {
        enable = true;
        keyMode = "vi";
        mouse = true;
        baseIndex = 1;
        escapeTime = 10; # snappy <Esc> in nvim
        historyLimit = 50000;
        terminal = "tmux-256color";
        plugins = with pkgs.tmuxPlugins; [ yank ];
        extraConfig = ''
          set -g focus-events on
          set -ag terminal-overrides ",xterm-ghostty:RGB"
          set -g renumber-windows on
          bind '"' split-window -v -c "#{pane_current_path}"
          bind %   split-window -h -c "#{pane_current_path}"
          bind h select-pane -L
          bind j select-pane -D
          bind k select-pane -U
          bind l select-pane -R
        '';
      };
    };
}
