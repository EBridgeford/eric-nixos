# Voice chat, the same on both desktops: Discord, and "Voice chat microphone", a second microphone without the room.
#
# The filter is DPDFNet from HushMic, on the CPU. Its voice hold keeps to the last voice that spoke close to the
# microphone, so a television across the room stays out during pauses too; plain noise suppressors let speech through.
# It is not the default source: Discord is pointed at it once, and Hex keeps the unfiltered microphone, so muting this
# one never mutes dictation. The filter's own input follows the default source.
{ inputs, ... }:
{
  flake.modules.nixos.workstation =
    { pkgs, ... }:
    {
      services.pipewire = {
        extraLadspaPackages = [
          (pkgs.callPackage ./_desktop/hushmic-ladspa.nix {
            src = inputs.hushmic;
            inherit (inputs._meta.hushmic) version;
          })
        ];
        configPackages = [
          (pkgs.writeTextDir "share/pipewire/filter-chain.conf.d/voice-chat.conf" (
            builtins.toJSON {
              "context.modules" = [
                {
                  name = "libpipewire-module-filter-chain";
                  args = {
                    "node.description" = "Voice chat microphone";
                    "media.name" = "Voice chat microphone";
                    "filter.graph".nodes = [
                      {
                        type = "ladspa";
                        name = "dpdfnet";
                        plugin = "libdpdfnet_ladspa";
                        label = "dpdfnet_mono";
                        control."Attenuation Limit (dB)" = 100.0;
                      }
                    ];
                    "audio.rate" = 48000;
                    "audio.channels" = 1;
                    "audio.position" = [ "MONO" ];
                    "capture.props" = {
                      "node.name" = "voice_chat_input";
                      # Runs only while something records from the filter; otherwise the open microphone would hold
                      # off the idle lock (sway-audio-idle-inhibit in desktop.nix).
                      "node.passive" = true;
                    };
                    "playback.props" = {
                      "node.name" = "voice_chat";
                      "media.class" = "Audio/Source";
                      "priority.session" = 100; # below every real microphone, so it is never the default by itself
                    };
                  };
                }
              ];
            }
          ))
        ];
      };
      # PipeWire's own unit for filters: a process of its own, so a crash in the plugin leaves the sound server up.
      systemd.user.services.filter-chain = {
        wantedBy = [ "pipewire.service" ];
        environment.HUSHMIC_VOICE_HOLD = "1";
      };
    };

  flake.modules.homeManager.workstation =
    { pkgs, ... }:
    {
      home.packages = [
        pkgs.discord
        # niri has no global shortcuts portal for Discord's own push-to-talk without a GNOME settings app, so the
        # binds act on the microphone instead (niri.kdl). `talk` only opens it for the hold; `toggle` stays.
        (pkgs.writeShellApplication {
          name = "voice-chat-mic";
          runtimeInputs = [
            pkgs.pulseaudio
            pkgs.libnotify
            pkgs.util-linux
          ];
          text = ''
            held="''${XDG_RUNTIME_DIR:-/run/user/$UID}/voice-chat-mic-held"
            # A quick tap starts the release while the press still runs; done out of order they would leave it open.
            exec 9>"$held.lock"
            flock 9
            muted() { [[ "$(LC_ALL=C pactl get-source-mute voice_chat)" == *yes ]]; }
            case "''${1:-}" in
              talk)
                if muted; then
                  touch "$held"
                  pactl set-source-mute voice_chat 0
                fi
                ;;
              release)
                if [[ -e "$held" ]]; then
                  rm "$held"
                  pactl set-source-mute voice_chat 1
                fi
                ;;
              toggle)
                pactl set-source-mute voice_chat toggle
                if muted; then state="muted: hold mouse 5 to talk"; else state="open"; fi
                notify-send --app-name="Voice chat" --expire-time=2000 "Voice chat microphone" "$state"
                ;;
              *)
                echo "usage: voice-chat-mic talk|release|toggle" >&2
                exit 2
                ;;
            esac
          '';
        })
      ];
    };
}
