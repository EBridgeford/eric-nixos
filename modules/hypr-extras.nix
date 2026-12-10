# Extra Hyprland workflow helpers on top of desktop.nix: a clipboard history menu with
# image previews, a keybind cheatsheet built from the running compositor, and the
# Hyprspace workspace overview plugin. hyprland.lua (unit A) binds clip-menu and keybinds.
_: {
  flake.modules.nixos.workstation.home-manager.sharedModules = [
    (
      { pkgs, ... }:
      {
        # Home-manager renders this as hl.plugin.load("<path>/lib/libhyprspace.so") in the
        # generated hyprland.lua; Hyprland >= 0.55 loads config plugins that way.
        wayland.windowManager.hyprland.plugins = [ pkgs.hyprlandPlugins.hyprspace ];

        home.packages = with pkgs; [
          # cliphist history in fuzzel: image entries get thumbnails as dmenu icons.
          (writeShellApplication {
            name = "clip-menu";
            runtimeInputs = [
              cliphist
              fuzzel
              wl-clipboard
              imagemagick
              coreutils
            ];
            text = ''
              set -euo pipefail

              cache_dir="''${XDG_CACHE_HOME:-$HOME/.cache}/cliphist/thumbs"
              mkdir -p "$cache_dir"

              entries="$(cliphist list)"
              if [ -z "$entries" ]; then
                fuzzel --dmenu --prompt "clipboard> " --placeholder "clipboard is empty" </dev/null >/dev/null || true
                exit 0
              fi

              # cliphist's preview is "<id>\t<text>" or, for images,
              # "<id>\t[[ binary data <size> <format> <w>x<h> ]]".
              # Fuzzel reads Rofi's extended dmenu protocol ("\0icon\x1f<path>") and only
              # loads PNG/SVG icons, so image entries are decoded to PNG thumbnails.
              # The menu is written to a file because bash variables cannot hold the NUL.
              menu="$(mktemp)"
              trap 'rm -f "$menu"' EXIT
              declare -A known=()
              ids=()
              while IFS=$'\t' read -r id preview; do
                [ -n "$id" ] || continue
                known["$id"]=1
                thumb=""
                case "$preview" in
                  "[[ binary data"*"png "* | "[[ binary data"*"jpeg "* | "[[ binary data"*"bmp "* | "[[ binary data"*"gif "* | "[[ binary data"*"tiff "*)
                    thumb="$cache_dir/$id.png"
                    if [ ! -s "$thumb" ]; then
                      tmp="$(mktemp)"
                      if printf '%s\t' "$id" | cliphist decode >"$tmp"; then
                        magick "''${tmp}[0]" -thumbnail 64x64 "$thumb" 2>/dev/null || rm -f "$thumb"
                      fi
                      rm -f "$tmp"
                    fi
                    [ -s "$thumb" ] || thumb=""
                    ;;
                esac
                ids+=("$id")
                if [ -n "$thumb" ]; then
                  printf '%s\0icon\x1f%s\n' "$preview" "$thumb" >>"$menu"
                else
                  printf '%s\n' "$preview" >>"$menu"
                fi
              done <<<"$entries"

              # --index keeps the numeric id out of the menu; --no-sort keeps the
              # cliphist order so the index maps back onto $ids.
              choice="$(fuzzel --dmenu --index --no-sort --prompt "clipboard> " <"$menu")" || exit 0
              [[ "$choice" =~ ^[0-9]+$ ]] || exit 0
              printf '%s\t' "''${ids[$choice]}" | cliphist decode | wl-copy

              # Drop thumbnails whose entry left the history.
              for thumb in "$cache_dir"/*.png; do
                [ -e "$thumb" ] || continue
                name="''${thumb##*/}"
                [ -n "''${known[''${name%.png}]:-}" ] || rm -f "$thumb"
              done
            '';
          })

          # Cheatsheet: hyprctl exposes the live bind registry (description or
          # dispatcher+arg), so the Lua config needs no second source of truth.
          (writeShellApplication {
            name = "keybinds";
            runtimeInputs = [
              fuzzel
              jq
            ];
            text = ''
              set -euo pipefail

              # hyprctl comes from the system Hyprland (see desktop.nix).
              hyprctl binds -j |
                jq -r '
                  def bit($b): ((.modmask / $b) | floor) % 2 == 1;
                  def combo:
                    ([ (if bit(64) then "SUPER" else empty end),
                       (if bit(4) then "CTRL" else empty end),
                       (if bit(1) then "SHIFT" else empty end),
                       (if bit(8) then "ALT" else empty end) ]
                     + [ (if .key != "" then .key
                          elif .keycode != 0 then "code:" + (.keycode | tostring)
                          else "?" end) ]
                     | join(" + "));
                  def action:
                    if (.description // "") != "" then .description
                    elif (.dispatcher | test("^HL\\.Dispatcher\\("))
                      then (.dispatcher | capture("^HL\\.Dispatcher\\((?<name>.*)\\)$") | .name)
                    elif (.arg // "") != "" then .dispatcher + " " + .arg
                    else .dispatcher end;
                  [ .[] | combo + "   " + action ] | sort | .[]' |
                fuzzel --dmenu --prompt "keybinds> " --placeholder "filter keybinds..." >/dev/null || true
            '';
          })
        ];
      }
    )
  ];
}
