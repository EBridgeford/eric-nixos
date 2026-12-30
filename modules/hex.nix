# Hex (https://github.com/anomalyco/hex), local voice dictation: hold right Alt, speak, and the text is pasted.
# Linux builds upstream's own Nix package and Home Manager module on our nixpkgs, whose glibc the graphics drivers
# need. Upstream has no Nix package for macOS, so the Mac gets the signed release app, a tack fixed pin.
# Nix owns updates on both: Hex's own update check is off. `tack update hex hex-darwin` moves them together.
{ config, inputs, ... }:
let
  inherit (config) meta;
  inherit (inputs._meta.hex-darwin) version;
in
{
  flake.modules.homeManager.workstation =
    { pkgs, ... }:
    {
      imports = [ inputs.hex.homeManagerModules.hex ];
      assertions = [
        {
          assertion = inputs._meta.hex.version == version;
          message = "hex pins drifted: hex is ${inputs._meta.hex.version}, hex-darwin is ${version}; run tack update hex hex-darwin";
        }
      ];
      programs.hex = {
        enable = true;
        package = inputs.hex.packages.${pkgs.stdenv.hostPlatform.system}.hex;
        autostart = true;
        installModel = true; # the speech model, downloaded once into ~/.local/share/hex
        settings = {
          paste_with_shift = true; # Ctrl+Shift+V: terminals take it, and so do Firefox, Chromium and Slack
          # Hex would keep the microphone open all the time, and that holds off the idle lock (desktop.nix).
          release_microphone_while_idle = true;
          # Free the model's video memory for games; the next dictation loads it again.
          "labs.unload_idle" = true;
          "labs.unload_idle_minutes" = 5;
        };
      };
      systemd.user.services.hex.Service.Environment = [ "HEX_DISABLE_UPDATES=1" ];
      home.packages = [
        # What right Alt runs (niri.kdl): never starts over a game, and always stops what it started.
        (pkgs.writeShellApplication {
          name = "dictate";
          runtimeInputs = [
            pkgs.jq
            pkgs.util-linux
          ];
          text = ''
            held="''${XDG_RUNTIME_DIR:-/run/user/$UID}/dictate-held"
            # A quick tap starts the release while the press still runs; done out of order Hex would keep listening.
            exec 9>"$held.lock"
            flock 9
            case "''${1:-}" in
              start)
                app="$(niri msg --json focused-window | jq -r '.app_id // ""')"
                # The app ids niri.kdl treats as games.
                if [[ "$app" =~ ^(steam_app_.*|gamescope)$ ]]; then exit 0; fi
                touch "$held"
                hex dictation start
                ;;
              stop)
                if [[ -e "$held" ]]; then
                  rm "$held"
                  hex dictation stop
                fi
                ;;
              *)
                echo "usage: dictate start|stop" >&2
                exit 2
                ;;
            esac
          '';
        })
      ];
    };

  flake.modules.darwin.macbook =
    { pkgs, ... }:
    let
      hex = pkgs.stdenvNoCC.mkDerivation {
        pname = "hex";
        inherit version;
        src = inputs.hex-darwin;
        nativeBuildInputs = [ pkgs.unzip ];
        # The pin's store path has no .zip suffix, so the default unpackPhase cannot tell the format.
        unpackPhase = "unzip -q $src";
        dontFixup = true; # any changed byte breaks the signature that macOS ties the permissions to
        installPhase = ''
          mkdir -p $out/Applications
          cp -R Hex.app $out/Applications/
        '';
        meta.platforms = [ "aarch64-darwin" ];
      };
    in
    {
      # copyApps puts it in ~/Applications/Home Manager Apps; Hex links its own `hex` command when it starts.
      home-manager.users.${meta.darwinUsername} = {
        home.packages = [ hex ];
        targets.darwin.defaults."anomaly.hex".DisableUpdates = true;
      };
    };
}
