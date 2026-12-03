# Desktop session helpers: polkit agent, clipboard history, screenshots, media keys,
# night light, on-screen display and screen recording.
{ config, ... }:
let
  hm = config.flake.modules.homeManager;
in
{
  flake.modules.nixos.session-utils = _: {
    home-manager.sharedModules = [ hm.session-utils ];
  };

  flake.modules.homeManager.session-utils =
    { pkgs, ... }:
    let
      record-screen = pkgs.writeShellScriptBin "record-screen" ''
        set -e
        rec="${pkgs.wl-screenrec}/bin/wl-screenrec"
        notify="${pkgs.libnotify}/bin/notify-send"
        pgrep="${pkgs.procps}/bin/pgrep"
        pkill="${pkgs.procps}/bin/pkill"
        nohup="${pkgs.coreutils}/bin/nohup"

        state_dir=$XDG_RUNTIME_DIR
        [ -n "$state_dir" ] || state_dir=/tmp
        state_file="$state_dir/record-screen.state"

        if "$pgrep" -x wl-screenrec >/dev/null 2>&1; then
          file=""
          if [ -r "$state_file" ]; then
            file=$(cat "$state_file")
          fi
          "$pkill" -INT -x wl-screenrec || true
          [ -n "$file" ] || file="$HOME/Videos/Recordings"
          "$notify" "Recording saved" "$file"
        else
          dir="$HOME/Videos/Recordings"
          mkdir -p "$dir"
          file="$dir/$(date +%Y%m%d-%H%M%S).mp4"
          printf '%s\n' "$file" > "$state_file"
          "$nohup" "$rec" -f "$file" >/dev/null 2>&1 &
          "$notify" "Recording started" "$file"
        fi
      '';
    in
    {
      services.hyprpolkitagent.enable = true;
      services.cliphist.enable = true;

      # Night light: 4500K from 21:00 until the 07:00 identity profile.
      services.hyprsunset = {
        enable = true;
        settings = {
          profile = [
            {
              time = "07:00";
              identity = true;
            }
            {
              time = "21:00";
              temperature = 4500;
            }
          ];
        };
      };

      # Volume/brightness/caps-lock OSD. The libinput backend is only needed for
      # caps-lock detection, which we do not show, so the default is fine.
      services.swayosd.enable = true;

      # PRINT annotates region screenshots in satty. Enter copies to the clipboard,
      # Ctrl+S saves to output-filename (the directory already exists for hyprshot).
      programs.satty = {
        enable = true;
        package = null; # satty is in home.packages below
        settings.general = {
          copy-command = "wl-copy";
          early-exit = true;
          output-filename = "~/Pictures/Screenshots/satty-%Y%m%d-%H%M%S.png";
        };
      };

      home.packages = with pkgs; [
        hyprshot
        satty
        grim
        slurp
        wl-clipboard
        playerctl
        brightnessctl
        wl-screenrec
        hyprpicker
        smile
        libnotify
        record-screen
      ];

      xdg.userDirs = {
        enable = true;
        createDirectories = true;
      };
    };
}
