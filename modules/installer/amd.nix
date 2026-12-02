# Bootstrap installer ISO for the `amd` host.
#
# Boot the ISO, get on the network, run `install-amd` (optionally with a
# /dev/disk/by-id path). It copies the repo snapshot baked into the ISO to
# /root/eric-nixos and runs scripts/install.sh amd. The install is online, so
# the ISO does not carry the desktop closure.
{
  config,
  inputs,
  lib,
  ...
}:
let
  # Captured from the outer (flake) config so perSystem below can refer to it
  # without the inner per-system `config` shadowing it.
  amdInstallerIso = config.flake.nixosConfigurations.amd-installer.config.system.build.isoImage;
in
{
  # NOT configurations.nixos: that would import the host's generated files.
  flake.nixosConfigurations = {
    amd-installer = inputs.nixpkgs.lib.nixosSystem {
      modules = [
        (
          { modulesPath, pkgs, ... }:
          let
            # The flake source is a read-only store path, so install.sh needs a
            # writable copy. git init/add makes it a git repo: install.sh
            # git-adds generated files and nix treats it as git+file.
            installAmd = pkgs.writeShellApplication {
              name = "install-amd";
              runtimeInputs = [
                pkgs.git
                pkgs.coreutils
              ];
              text = ''
                # Re-exec as root; the ISO's nixos user has passwordless sudo.
                if [ "$(id -u)" -ne 0 ]; then
                  exec sudo -- "$0" "$@"
                fi

                if [ ! -d /root/eric-nixos ]; then
                  cp -a ${inputs.self} /root/eric-nixos
                fi
                chmod -R u+w /root/eric-nixos

                cd /root/eric-nixos
                git init -q -b main
                git add -A

                exec /root/eric-nixos/scripts/install.sh amd "$@"
              '';
            };
          in
          {
            imports = [ "${modulesPath}/installer/cd-dvd/installation-cd-minimal.nix" ];

            nixpkgs.hostPlatform = "x86_64-linux";

            nix.settings.experimental-features = [
              "nix-command"
              "flakes"
            ];

            environment.systemPackages = [
              pkgs.git
              installAmd
            ];

            # Name the artifact eric-nixos-amd-installer.iso. iso-image.nix sets
            # image.baseName itself, so this needs mkForce.
            image.baseName = lib.mkForce "eric-nixos-amd-installer";

            # The minimal ISO sets this too; types.lines concatenates.
            services.getty.helpLine = lib.mkAfter ''

              To install the amd desktop (ERASES the chosen disk):
              connect to the network (nmtui), then run: install-amd
            '';
          }
        )
      ];
    };
  };

  perSystem =
    { system, ... }:
    {
      # Only buildable on x86_64-linux; skipped on the Mac.
      packages = lib.optionalAttrs (system == "x86_64-linux") {
        amd-installer-iso = amdInstallerIso;
      };
    };
}
