{
  config,
  lib,
  ...
}:
let
  user = config.meta.username;
  inherit (config.flake.modules) nixos;
in
{
  perSystem =
    { pkgs, system, ... }:
    let
      pactl = "${pkgs.pulseaudio}/bin/pactl";
      # A mouse whose forward side button (BTN_EXTRA) is held for three seconds.
      mouse5 = pkgs.writers.writePython3 "mouse5" { libraries = [ pkgs.python3Packages.evdev ]; } ''
        import time
        from evdev import UInput, ecodes as e

        buttons = [e.BTN_LEFT, e.BTN_RIGHT, e.BTN_MIDDLE, e.BTN_SIDE, e.BTN_EXTRA]
        caps = {e.EV_KEY: buttons, e.EV_REL: [e.REL_X, e.REL_Y]}
        with UInput(caps, name="mouse5") as mouse:
            time.sleep(2)
            mouse.write(e.EV_KEY, e.BTN_EXTRA, 1)
            mouse.syn()
            time.sleep(3)
            mouse.write(e.EV_KEY, e.BTN_EXTRA, 0)
            mouse.syn()
            time.sleep(1)
      '';
    in
    {
      checks = lib.optionalAttrs (system == "x86_64-linux") {
        vm-desktop = pkgs.testers.runNixOSTest {
          name = "vm-desktop";
          globalTimeout = 1800; # the default 3600 is too long to sit on a hang
          node.pkgsReadOnly = false; # the node sets nixpkgs.config and hostPlatform itself
          nodes.machine =
            { lib, ... }:
            {
              imports = [ nixos.workstation ];
              # virtio-gpu gives niri a DRM device; -vga none leaves it as the only card.
              virtualisation.memorySize = 6144;
              virtualisation.cores = 4;
              virtualisation.qemu.options = [ "-vga none -device virtio-gpu-pci" ];
              nixpkgs.overlays = lib.mkAfter [
                (_final: prev: {
                  # The VM has no GPU, so Mesa's software EGL is all niri gets, and its DRM backend refuses
                  # that. This test-only build lets it through; the shipped niri keeps the check.
                  niri = prev.niri.overrideAttrs (old: {
                    postPatch =
                      (old.postPatch or "")
                      + "\n"
                      + ''
                        substituteInPlace src/backend/tty.rs --replace-fail "!egl_device.is_software()," "true,"
                        # Mesa's software device has no render node, so niri would register the card node and then look
                        # up the render node it found at startup. Register that node instead.
                        substituteInPlace src/backend/tty.rs --replace-fail ".unwrap_or(node);" ".unwrap_or(self.primary_render_node);"
                      '';
                    doCheck = false; # the unit tests add minutes to a build this test only needs once
                  });
                })
              ];
              # Typed at tuigreet, which also unlocks the keyring, and at the lock screen.
              users.users.${user}.password = "test";
              # QEMU disks expose no SMART data, so smartd (enabled for real hosts in
              # system.nix) exits 17 and trips the no-failed-units assertion.
              services.smartd.enable = lib.mkForce false;
            };
          testScript = ''
            import json, shlex
            user = "${user}"
            uid = ""
            sid = ""
            ghostty = "com.mitchellh.ghostty"
            zz = f"/home/{user}/.config/noctalia/zz-test.toml"
            # A transient unit gets only the user manager's PATH, so put the user's profile in front.
            user_path = f"PATH=/etc/profiles/per-user/{user}/bin:/run/current-system/sw/bin:$PATH"

            def as_user(cmd):
                inner = f"XDG_RUNTIME_DIR=/run/user/{uid} {cmd}"
                return f"su - {user} -c {shlex.quote(inner)}"

            def in_session(cmd):
                # The user manager's environment, which niri-session filled with WAYLAND_DISPLAY,
                # NIRI_SOCKET and SSH_AUTH_SOCK.
                inner = shlex.quote(user_path + "; " + cmd)
                return machine.execute(as_user(f"systemd-run --user --wait --pipe --quiet --collect sh -c {inner}"))

            def start_unit(unit, cmd):
                inner = shlex.quote(user_path + "; " + cmd)
                machine.succeed(as_user(f"systemd-run --user --unit={unit} --quiet sh -c {inner}"))

            def niri_json(what):
                status, out = in_session(f"niri msg --json {what}")
                try:
                    return json.loads(out) if status == 0 else None
                except ValueError:
                    return None

            def niri_act(action):
                status, out = in_session(f"niri msg action {action}")
                assert status == 0, f"niri msg action {action} failed: {out}"

            def wait_for(label, check, timeout=30):
                for _ in range(timeout):
                    value = check()
                    if value:
                        return value
                    machine.sleep(1)
                raise AssertionError(f"timed out after {timeout}s waiting for {label}")

            def snap(name):
                try:
                    machine.screenshot(name)
                except Exception as e:  # a screenshot must never fail the test
                    print(f"could not capture the {name} screenshot: {e}")

            def no_fail(label, out):
                assert not out.strip(), f"{label}:\n{out}"

            def ghostty_windows():
                return [w for w in (niri_json("windows") or []) if w.get("app_id") == ghostty]

            def workspaces():
                return niri_json("workspaces") or []

            def focused_workspace():
                return next((w for w in workspaces() if w.get("is_focused")), {})

            def scratch_ids():
                return [w["id"] for w in workspaces() if w.get("name") == "scratch"]

            def windows_on_scratch():
                ids = scratch_ids()
                return [w for w in (niri_json("windows") or []) if w.get("workspace_id") in ids]

            def layer_namespaces():
                return [layer.get("namespace", "") for layer in (niri_json("layers") or [])]

            def noctalia_panels():
                return [ns for ns in layer_namespaces() if ns.startswith("noctalia-") and "panel" in ns]

            def overview_open():
                return bool((niri_json("overview-state") or {}).get("is_open"))

            def locked_hint():
                return machine.succeed(f"loginctl show-session {sid} -p LockedHint --value").strip()

            def main_pid(unit):
                return machine.succeed(as_user(f"systemctl --user show -p MainPID --value {unit}")).strip()

            def unit_active(unit):
                return machine.execute(as_user(f"systemctl --user is-active {unit}"))[1].strip() == "active"

            def environ(pid, name):
                return machine.succeed(f"tr '\\0' '\\n' < /proc/{pid}/environ | grep '^{name}=' || true").strip()

            def dpms():
                return machine.succeed("cat /sys/class/drm/card*-Virtual-1/dpms").strip()

            def unlock_with_password():
                machine.send_chars("test\n")
                wait_for("the password to unlock the session", lambda: locked_hint() == "no")

            start_all()
            try:
                machine.wait_for_unit("multi-user.target")
                machine.wait_for_unit("greetd.service")
                uid = machine.succeed(f"id -u {user}").strip()

                with subtest("login: tuigreet starts the niri session"):
                    machine.wait_until_tty_matches("1", "Username", timeout=60)
                    snap("greeter")
                    machine.send_chars(f"{user}\n")
                    machine.wait_until_tty_matches("1", "Password", timeout=30)
                    machine.send_chars("test\n")

                with subtest("session: niri, Noctalia and the audio idle inhibitor are up"):
                    for unit in ["niri.service", "graphical-session.target", "noctalia.service", "sway-audio-idle-inhibit.service"]:
                        # Not wait_for_unit: it gives up on a unit that the login shell has yet to start.
                        wait_for(unit, lambda unit=unit: unit_active(unit), timeout=120)
                    outputs = wait_for("niri outputs", lambda: niri_json("outputs"))
                    print(f"niri outputs: {outputs}")
                    wait_for("the noctalia bar layer", lambda: any(ns.startswith("noctalia-bar") for ns in layer_namespaces()))
                    wait_for("the noctalia backdrop layer", lambda: any(ns.startswith("noctalia-backdrop") for ns in layer_namespaces()))
                    print(f"layer namespaces: {layer_namespaces()}")
                    want = f"SSH_AUTH_SOCK=/run/user/{uid}/gcr/ssh"
                    niri_env = environ(main_pid("niri.service"), "SSH_AUTH_SOCK")
                    noctalia_env = environ(main_pid("noctalia.service"), "SSH_AUTH_SOCK")
                    assert niri_env == want, f"niri's SSH_AUTH_SOCK is {niri_env!r}, want {want!r}"
                    assert noctalia_env == want, f"noctalia's SSH_AUTH_SOCK is {noctalia_env!r}, want {want!r}"
                    machine.sleep(5)
                    snap("desktop")

                with subtest("keys: terminals, overview, launcher and notifications"):
                    machine.send_key("meta_l-ret")
                    machine.send_key("meta_l-ret")
                    wait_for("two ghostty windows", lambda: len(ghostty_windows()) == 2, timeout=120)
                    machine.sleep(2)
                    snap("windows")

                    machine.send_key("meta_l-tab")
                    wait_for("the overview to open on Super+Tab", overview_open)
                    machine.sleep(2)
                    snap("overview")
                    machine.send_key("meta_l-tab")
                    wait_for("the overview to close on Super+Tab", lambda: not overview_open())

                    machine.send_key("meta_l")
                    wait_for("the overview to open on a bare Super", overview_open)
                    machine.send_key("meta_l")
                    wait_for("the overview to close on a bare Super", lambda: not overview_open())

                    machine.send_key("meta_l-spc")
                    wait_for("the launcher panel layer", noctalia_panels)
                    machine.sleep(2)
                    snap("launcher")
                    machine.send_key("esc")
                    machine.sleep(1)
                    print(f"noctalia panels after esc: {noctalia_panels()}")

                    machine.send_key("meta_l-n")
                    machine.sleep(2)
                    snap("control-center")
                    machine.send_key("esc")
                    machine.sleep(1)

                with subtest("clipboard: Super+V and Super+C work"):
                    # 60 ms is a quick human tap. At send_key's 10 ms, Super's release can still race wtype's modifier.
                    marker = "clip-marker-7f3a"
                    start_unit("test-clipboard", f"printf %s {marker} | wl-copy --foreground")
                    machine.sleep(2)
                    for attempt in range(5):
                        machine.execute("rm -f /tmp/paste")
                        machine.send_chars("cat > /tmp/paste\n")
                        machine.wait_until_succeeds("test -e /tmp/paste", timeout=30)
                        machine.send_monitor_command("sendkey meta_l-v 60")
                        machine.sleep(1)
                        machine.send_key("ret")
                        machine.send_key("ctrl-d")
                        machine.sleep(1)
                        got = machine.succeed("cat /tmp/paste")
                        assert got == marker + "\n", f"paste {attempt}: got {got!r}"
                    for attempt in range(5):
                        machine.send_chars(f"clear; echo copied-{attempt}\n")
                        machine.sleep(1)
                        machine.send_key("ctrl-shift-a")  # Ghostty's select all
                        machine.sleep(1)
                        machine.send_monitor_command("sendkey meta_l-c 60")
                        machine.sleep(1)
                        got = in_session("wl-paste --no-newline")[1]
                        assert f"copied-{attempt}" in got, f"copy {attempt}: got {got!r}"
                with subtest("scratchpad: Super+Shift+S sends a window to a named workspace and back"):
                    assert {"main", "web"} <= {w.get("name") for w in workspaces()}, "main and web are missing before the send"
                    focus_before = focused_workspace().get("id")
                    machine.send_key("meta_l-shift-s")
                    wait_for("one window on the scratch workspace", lambda: len(windows_on_scratch()) == 1)
                    assert {"main", "web"} <= {w.get("name") for w in workspaces()}, "main or web went away on the send"
                    assert focused_workspace().get("id") == focus_before, "the send moved focus to another workspace"

                    machine.send_key("meta_l-s")
                    wait_for("scratch to take focus", lambda: focused_workspace().get("name") == "scratch")
                    machine.send_key("meta_l-s")
                    wait_for("focus to leave scratch", lambda: focused_workspace().get("name") != "scratch")
                    machine.send_key("meta_l-s")
                    wait_for("scratch to take focus again", lambda: focused_workspace().get("name") == "scratch")
                    machine.send_key("meta_l-shift-s")
                    wait_for("the scratch workspace to disappear", lambda: not scratch_ids())
                    assert len(ghostty_windows()) == 2, "the window did not come back from scratch"

                with subtest("hex: the service runs, and right Alt dictates while it is held, but not in a game"):
                    wait_for("hex.service", lambda: unit_active("hex.service"), timeout=60)
                    # Dictation itself needs the speech model, which the sandbox cannot download.
                    status = json.loads(in_session("hex status --json")[1])
                    assert status["features"]["release_microphone_while_idle"], "Hex would hold the microphone, and the lock, open"
                    # `dictate` leaves this file while a dictation it started is held.
                    def dictating():
                        return machine.execute(f"test -e /run/user/{uid}/dictate-held")[0] == 0

                    machine.send_monitor_command("sendkey alt_r 3000")
                    wait_for("right Alt to start a dictation", dictating, timeout=3)
                    wait_for("its release to stop it", lambda: not dictating(), timeout=10)
                    # QEMU waits as long as the last key was held before it sends the next.
                    # Held while a game takes the focus: the release must still stop it.
                    machine.send_monitor_command("sendkey alt_r 10000")
                    wait_for("a dictation before the game opens", dictating, timeout=10)
                    start_unit("test-game", "exec ghostty --class=steam_app_1.test --gtk-single-instance=false")
                    game_focused = lambda: (niri_json("focused-window") or {}).get("app_id") == "steam_app_1.test"
                    wait_for("the game to have focus", game_focused, timeout=10)
                    assert dictating(), "the dictation stopped before the key was released"
                    wait_for("the release in the game to stop it", lambda: not dictating(), timeout=20)
                    spawned = lambda: machine.succeed(as_user("journalctl --user -b --no-pager")).count("Started niri-spawn-")
                    before = spawned()
                    machine.send_monitor_command("sendkey alt_r 3000")
                    for _ in range(20):
                        assert not dictating(), "right Alt started a dictation in a game"
                        machine.sleep(1)
                    assert spawned() == before + 2, "right Alt was not pressed and released in the game"
                    machine.succeed(as_user("systemctl --user stop test-game"))
                    wait_for("the game to close", lambda: not game_focused())
                    machine.succeed("test -c /dev/ntsync")

                with subtest("voice chat: the filter runs only while something records, and mouse 5 opens a muted microphone"):
                    def recording():
                        return "sway-audio-idle-inhibit" in machine.succeed("systemd-inhibit --list --no-pager").lower()

                    def mic_muted():
                        return "yes" in in_session("LC_ALL=C ${pactl} get-source-mute voice_chat")[1]

                    wait_for("filter-chain.service", lambda: unit_active("filter-chain.service"))
                    start_unit("test-mic", "exec pw-cli -m create-node adapter '{ factory.name=support.null-audio-sink node.name=test_mic media.class=Audio/Source/Virtual priority.session=2000 audio.position=[MONO] }'")
                    wait_for("the test microphone as the default", lambda: in_session("${pactl} get-default-source")[1].strip() == "test_mic")
                    machine.sleep(3)
                    print(in_session("${pactl} list source-outputs; pw-cli ls Node | grep -A8 voice_chat; systemd-inhibit --list")[1])
                    assert not recording(), "the filter holds the microphone, and the lock, open"
                    start_unit("test-record", "pw-record --target voice_chat /tmp/voice.wav || true")
                    wait_for("the idle inhibitor while recording", recording)
                    machine.sleep(5)
                    print(in_session("${pactl} list source-outputs; pw-link -l")[1])
                    machine.succeed(as_user("systemctl --user stop test-record"))
                    wait_for("the idle inhibitor to go", lambda: not recording())
                    assert int(machine.succeed("stat -c %s /tmp/voice.wav")) > 100000, "nothing came out of the filter"
                    filter_log = machine.succeed(as_user("journalctl --user -b --no-pager -u filter-chain.service"))
                    print(filter_log)
                    assert "voice hold: on" in filter_log and "inference: native" in filter_log, "the filter is not running as set up"
                    machine.send_key("meta_l-ctrl-m")
                    wait_for("the voice chat microphone to be muted", mic_muted)
                    # Alone, then in a fullscreen window with Shift held, as in a game.
                    for held, prepare in ((False, "true"), (True, "niri msg action fullscreen-window")):
                        assert in_session(prepare)[0] == 0
                        if held:
                            machine.send_monitor_command("sendkey shift 9000")
                        machine.succeed("${mouse5} >&2 &")
                        wait_for("mouse 5 to open the microphone", lambda: not mic_muted(), timeout=10)
                        wait_for("its release to mute the microphone", mic_muted, timeout=10)
                    assert in_session("niri msg action fullscreen-window")[0] == 0
                    machine.send_key("meta_l-ctrl-m")
                    wait_for("the voice chat microphone to open", lambda: not mic_muted())

                with subtest("lock: Super+Escape locks, and a shell crash brings the lock back"):
                    status, sid = in_session("printenv XDG_SESSION_ID")
                    sid = sid.strip()
                    assert status == 0 and sid, f"XDG_SESSION_ID is not set in the user manager: {sid!r}"
                    machine.send_key("meta_l-esc")
                    wait_for("LockedHint yes after Super+Escape", lambda: locked_hint() == "yes")
                    snap("lock")
                    old_pid = main_pid("noctalia.service")
                    machine.succeed(f"kill -9 {old_pid}")
                    wait_for(
                        "noctalia.service to restart with a new pid",
                        lambda: main_pid("noctalia.service") not in (old_pid, "0") and unit_active("noctalia.service"),
                        timeout=60,
                    )
                    # The start hook puts the lock back up about two seconds in, and keys typed in the two after that are lost.
                    machine.sleep(8)
                    unlock_with_password()
                    assert niri_json("outputs"), "niri stopped answering after the unlock"
                    snap("after-unlock")

                with subtest("idle: an idle inhibitor holds the lock; without it the lock and screen-off follow"):
                    # sway-audio-idle-inhibit does this while audio plays. It starts first, so the timers never run unheld.
                    start_unit("test-idle-inhibit", "exec systemd-inhibit --what=idle --why=test sleep 1000")
                    machine.sleep(2)
                    toml = "\n".join([
                        "[idle]",
                        "pre_action_fade_seconds = 1",
                        "",
                        "[idle.behavior.lock]",
                        "timeout = 6",
                        'action = "lock"',
                        "enabled = true",
                        "",
                        "[idle.behavior.screen-off]",
                        "timeout = 12",
                        'action = "screen_off"',
                        "enabled = true",
                        "",
                    ])
                    machine.succeed(f"mkdir -p /home/{user}/.config/noctalia && cat > {zz} <<'EOF'\n{toml}EOF\nchown {user} {zz}")
                    machine.sleep(20)
                    assert locked_hint() == "no", "the lock came on under an idle inhibitor"
                    assert dpms() == "On", f"the screen went off under an idle inhibitor: {dpms()}"
                    machine.succeed(as_user("systemctl --user stop test-idle-inhibit"))
                    wait_for("the lock once the inhibitor is gone", lambda: locked_hint() == "yes", timeout=60)
                    wait_for("the monitor to turn off", lambda: dpms() == "Off", timeout=60)
                    machine.send_key("shift")
                    wait_for("the monitor to come back on", lambda: dpms() == "On", timeout=30)
                    unlock_with_password()

                    # A silent game played with a controller sends nothing else that would hold the lock.
                    start_unit("test-gamemode", "exec gamemoderun sleep 1000")
                    machine.sleep(20)
                    print(in_session("gamemoded -s")[1])
                    print(machine.succeed(as_user("journalctl --user -u gamemoded -b --no-pager")))
                    assert locked_hint() == "no", "the lock came on under gamemoderun"
                    machine.succeed(as_user("systemctl --user stop test-gamemode"))
                    wait_for("the lock once the game has exited", lambda: locked_hint() == "yes", timeout=60)
                    wait_for("the monitor to turn off", lambda: dpms() == "Off", timeout=60)
                    machine.send_key("shift")
                    wait_for("the monitor to come back on", lambda: dpms() == "On", timeout=30)
                    unlock_with_password()
                    machine.succeed(f"rm {zz}")

                with subtest("health: no failed units, no core dumps, no unknown settings"):
                    machine.sleep(15)  # units that start and then crash are only visible after a grace period
                    no_fail("failed system units", machine.succeed("systemctl --failed --no-legend --plain"))
                    no_fail("failed user units", machine.succeed(as_user("systemctl --user --failed --no-legend --plain")))
                    no_fail("core dumps", machine.succeed("coredumpctl list --no-legend --no-pager 2>/dev/null || true"))
                    noctalia_log = machine.succeed(as_user("journalctl --user -u noctalia.service -b --no-pager"))
                    unknown = [line for line in noctalia_log.splitlines() if "unknown setting" in line.lower()]
                    assert not unknown, "noctalia reported unknown settings:\n" + "\n".join(unknown)
            except Exception:
                for label, cmd in [
                    ("failed system units", "systemctl --failed --no-pager"),
                    ("failed user units", as_user("systemctl --user --failed --no-pager")),
                    ("machine journal", "journalctl -b --no-pager -n 300"),
                    ("user journal", as_user("journalctl --user -b --no-pager -n 300")),
                    ("niri journal", as_user("journalctl --user -u niri.service -b --no-pager -n 300")),
                    ("noctalia journal", as_user("journalctl --user -u noctalia.service -b --no-pager -n 300")),
                ]:
                    try:
                        status, output = machine.execute(cmd); print(f"===== {label} (exit {status}) ====="); print(output)
                    except Exception as e: print(f"===== {label} unavailable: {e} =====")
                raise
          '';
        };
      };
    };
}
