{
  config,
  lib,
  ...
}:
let
  user = config.meta.username;
  nixos = config.flake.modules.nixos;
in
{
  perSystem =
    { pkgs, system, ... }:
    {
      # Only Linux can run the VM; the Darwin side still evaluates the rest of the flake.
      checks = lib.optionalAttrs (system == "x86_64-linux") {
        vm-desktop = pkgs.testers.runNixOSTest {
          name = "vm-desktop";

          # Seconds; the driver's default of 3600 is too long for CI to sit on a hang.
          globalTimeout = 1800;

          # The test pins nixpkgs.pkgs (making the nixpkgs.* options read-only),
          # but our workstation modules set nixpkgs.config.allowUnfree and
          # nixpkgs.hostPlatform, so let the node evaluate nixpkgs itself.
          node.pkgsReadOnly = false;

          nodes.machine =
            { config, lib, ... }:
            {
              imports = [ nixos.workstation ];

              # The test VM's virtio-gpu has no virgl, so hyprtoolkit clients cannot
              # create a GPU EGL display; hyprpaper 0.8.5 segfaults there. Real
              # hardware (which does have working EGL) is checked via INSTALL.md.
              home-manager.sharedModules = [
                { services.hyprpaper.enable = lib.mkForce false; }
              ];

              # Same device setup as nixos/tests/sway.nix: the default -vga std
              # has no DRM driver Hyprland can use. virtio-gpu gives Mesa's
              # llvmpipe/kms_swrast a KMS device to render on.
              virtualisation = {
                # Matches Hyprland's own NixOS test (nix/tests/default.nix):
                # "Might crash with less"; GitHub runners have 4 vCPU / 16 GB.
                memorySize = 8192;
                cores = 4;
                qemu.options = [ "-vga none -device virtio-gpu-pci" ];
              };

              # Verbose aquamarine/Hyprland logs in the CI output if the compositor
              # misbehaves (the upstream test sets both).
              environment.variables = {
                AQ_TRACE = "1";
                HYPRLAND_TRACE = "1";
              };

              # Autologin straight into the compositor instead of tuigreet.
              services.greetd = {
                restart = false;
                settings.initial_session = {
                  command = "${config.programs.hyprland.package}/bin/start-hyprland";
                  inherit user;
                };
              };
            };

          # Run helper commands against the only Hyprland instance as the user,
          # so the instance signature and XDG_RUNTIME_DIR are found.
          testScript = ''
            import datetime as dt
            import json

            user = "${user}"

            start_all()

            # uid is assigned below; keep a default so the failure path can still run.
            uid = ""

            try:
                machine.wait_for_unit("multi-user.target")
                machine.wait_for_unit("greetd.service")

                uid = machine.succeed(f"id -u {user}").strip()

                def hyprctl(*args):
                    cmd = " ".join(args)
                    return machine.execute(
                        f"su - {user} -c 'XDG_RUNTIME_DIR=/run/user/{uid} hyprctl -i 0 {cmd}'"
                    )

                # Hyprland needs a while to bring up the DRM backend and its IPC socket.
                machine.wait_until_succeeds(
                    f"su - {user} -c 'XDG_RUNTIME_DIR=/run/user/{uid} hyprctl -i 0 version'",
                    timeout=dt.timedelta(seconds=300),
                )

                # The compositor starts hyprland-session.target, which everything below hangs off.
                machine.wait_for_unit("graphical-session.target", user)
                for unit in [
                    "waybar.service",
                    "hypridle.service",
                    "hyprpolkitagent.service",
                ]:
                    machine.wait_for_unit(unit, user)

                # Hyprland's JSON configerrors output is "[]" when clean; the plain form is empty.
                status, errors = hyprctl("configerrors")
                assert status == 0, f"hyprctl configerrors failed: {errors}"
                assert errors.strip() == "", f"Hyprland reported config errors:\n{errors}"

                status, monitors = hyprctl("-j", "monitors")
                assert status == 0, f"hyprctl monitors failed: {monitors}"
                monitors = json.loads(monitors)
                assert len(monitors) >= 1, f"Hyprland did not see a monitor: {monitors}"

                # Units that start and then crash are only visible after a grace period.
                machine.sleep(15)

                out = machine.succeed("systemctl --failed --no-legend --plain")
                assert out.strip() == "", f"failed system units:\n{out}"
                out = machine.succeed(
                    f"su - {user} -c 'XDG_RUNTIME_DIR=/run/user/{uid} systemctl --user --failed --no-legend --plain'"
                )
                assert out.strip() == "", f"failed user units:\n{out}"
                out = machine.succeed("coredumpctl list --no-legend --no-pager 2>/dev/null || true")
                assert out.strip() == "", f"core dumps:\n{out}"

                try:
                    machine.screenshot("desktop")
                except Exception as e:  # artifact only: never fail the test over it
                    print(f"could not capture the desktop screenshot: {e}")
            except Exception:
                # On any failure dump the journals and compositor log so CI output is actionable.
                def dump(label, cmd):
                    try:
                        status, output = machine.execute(cmd)
                        print(f"===== {label} (exit {status}) =====")
                        print(output)
                    except Exception as e:
                        print(f"===== {label} unavailable: {e} =====")

                dump("failed system units", "systemctl --failed --no-pager")
                dump(
                    "failed user units",
                    f"su - {user} -c 'XDG_RUNTIME_DIR=/run/user/{uid} systemctl --user --failed --no-pager'",
                )
                dump("machine journal", "journalctl -b --no-pager -n 300")
                dump(
                    "user journal",
                    f"su - {user} -c 'journalctl --user -b --no-pager -n 300'",
                )
                dump(
                    "hyprland log",
                    f"cat /run/user/{uid}/hypr/*/hyprland.log | tail -200",
                )
                raise
          '';
        };
      };
    };
}
