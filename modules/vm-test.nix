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
    {
      checks = lib.optionalAttrs (system == "x86_64-linux") {
        vm-desktop = pkgs.testers.runNixOSTest {
          name = "vm-desktop";
          globalTimeout = 1800; # the default 3600 is too long to sit on a hang
          node.pkgsReadOnly = false; # the node sets nixpkgs.config and hostPlatform itself
          nodes.machine =
            { config, lib, ... }:
            {
              imports = [ nixos.workstation ];
              # No virgl, so the GPU wallpaper daemon (wpaperd) cannot be used; -vga std has
              # no DRM either, hence virtio-gpu for Hyprland itself.
              home-manager.sharedModules = [ { services.wpaperd.enable = lib.mkForce false; } ];
              virtualisation.memorySize = 8192; # Hyprland's own test: "Might crash with less"
              virtualisation.cores = 4;
              virtualisation.qemu.options = [ "-vga none -device virtio-gpu-pci" ];
              # QEMU disks expose no SMART data, so smartd (enabled for real hosts in
              # system.nix) exits 17 and trips the no-failed-units assertion.
              services.smartd.enable = lib.mkForce false;
              environment.variables.AQ_TRACE = "1";
              environment.variables.HYPRLAND_TRACE = "1";
              services.greetd.settings.initial_session = {
                command = lib.getExe' config.programs.hyprland.package "start-hyprland";
                inherit user;
              };
            };
          testScript = ''
            import datetime as dt, json
            user = "${user}"
            uid = ""
            start_all()
            def as_user(cmd):
                return f"su - {user} -c 'XDG_RUNTIME_DIR=/run/user/{uid} {cmd}'"
            def hyprctl(*args):
                return machine.execute(as_user("hyprctl -i 0 " + " ".join(args)))
            def no_fail(label, out):
                assert not out.strip(), f"{label}:\n{out}"
            try:
                machine.wait_for_unit("multi-user.target")
                machine.wait_for_unit("greetd.service")
                uid = machine.succeed(f"id -u {user}").strip()
                # Hyprland needs a while to bring up the DRM backend and its IPC socket.
                machine.wait_until_succeeds(as_user("hyprctl -i 0 version"), timeout=dt.timedelta(seconds=300))
                machine.wait_for_unit("graphical-session.target", user)
                for unit in ["waybar.service", "hypridle.service", "hyprpolkitagent.service"]:
                    machine.wait_for_unit(unit, user)
                # Hyprland's JSON configerrors is "[]" when clean; the plain form is empty.
                status, errors = hyprctl("configerrors")
                assert status == 0, f"hyprctl configerrors failed: {errors}"
                no_fail("Hyprland reported config errors", errors)
                status, monitors = hyprctl("-j", "monitors")
                assert status == 0, f"hyprctl monitors failed: {monitors}"
                monitors = json.loads(monitors)
                assert monitors, f"Hyprland did not see a monitor: {monitors}"
                # Units that start and then crash are only visible after a grace period.
                machine.sleep(15)
                no_fail("failed system units", machine.succeed("systemctl --failed --no-legend --plain"))
                no_fail("failed user units", machine.succeed(as_user("systemctl --user --failed --no-legend --plain")))
                no_fail("core dumps", machine.succeed("coredumpctl list --no-legend --no-pager 2>/dev/null || true"))
                # Printed for the log, never asserted: the screenshot is the visual check.
                for opt in ["general:gaps_out", "plugin:overview:panelColor"]:
                    status, out = hyprctl("getoption", opt)
                    print(f"hyprctl getoption {opt} (exit {status}):\n{out}")
                status, out = hyprctl("plugin", "list")
                print(f"hyprctl plugin list (exit {status}):\n{out}")
                try: machine.screenshot("desktop")
                except Exception as e:  # a screenshot must never fail the test
                    print(f"could not capture the desktop screenshot: {e}")
            except Exception:
                for label, cmd in [
                    ("failed system units", "systemctl --failed --no-pager"),
                    ("failed user units", as_user("systemctl --user --failed --no-pager")),
                    ("machine journal", "journalctl -b --no-pager -n 300"),
                    ("user journal", as_user("journalctl --user -b --no-pager -n 300")),
                    ("hyprland log", f"cat /run/user/{uid}/hypr/*/hyprland.log | tail -200"),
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
