# One installer image per NixOS host: `nix build .#<host>-installer-iso`. It boots straight into scripts/install.sh, which
# asks for the drive and a password. The host's finished system is in the image, so nothing is downloaded or built.
# The image holds no secrets, but it does hold unfree software (the Nvidia driver, Steam): do not publish it.
{
  config,
  inputs,
  lib,
  ...
}:
let
  inherit (config) flake meta;
  installer =
    host:
    let
      target = flake.nixosConfigurations.${host}.config;
    in
    { modulesPath, pkgs, ... }:
    {
      imports = [ "${modulesPath}/installer/cd-dvd/installation-cd-minimal.nix" ];
      nixpkgs.hostPlatform = "x86_64-linux";
      nix.settings.experimental-features = [
        "nix-command"
        "flakes"
      ];
      environment.systemPackages = [
        pkgs.git
        (pkgs.writeShellApplication {
          name = "install-${host}";
          runtimeInputs = [ pkgs.git ];
          text = ''
            if [ "$(id -u)" -ne 0 ]; then
              exec sudo -- "$0" "$@"
            fi
            export PREBUILT_SYSTEM=${target.system.build.toplevel}
            export PREBUILT_DISKO=${lib.getExe target.system.build.destroyFormatMount}
            export PREBUILT_DEVICE=${target.disko.devices.disk.main.device}
            export PREBUILT_USER=${meta.username}
            export PREBUILT_FLAKE_DIR=${target.programs.nh.flake}
            export REPO_URL=${meta.repoUrl}
            export REPO_REV=${inputs.self.rev or ""}

            rm -rf /root/${meta.repoDir}
            cp -a ${inputs.self} /root/${meta.repoDir}
            chmod -R u+w /root/${meta.repoDir}
            /root/${meta.repoDir}/scripts/install.sh ${host} "$@"
            read -rp "Remove the USB stick and press Enter to restart. " _
            systemctl reboot
          '';
        })
      ];
      # nouveau leaves the 3080 Ti without a picture; this keeps it to the firmware's plain text screen. For the image
      # only: the installed system needs the Nvidia driver's own modesetting.
      boot.kernelParams = lib.optional (host == "nvidia") "nomodeset";
      # Once per boot, on the first console; Ctrl+C or an error leaves a shell.
      programs.bash.loginShellInit = ''
        if [ "$(tty)" = /dev/tty1 ] && mkdir /tmp/installer-started 2>/dev/null; then
          install-${host} || echo "Stopped. To start again: install-${host}"
        fi
      '';
      services.getty.helpLine = lib.mkAfter ''

        Installer for the ${host} desktop: install-${host} [disk]
      '';
      isoImage.squashfsCompression = "zstd -Xcompression-level 6"; # level 19 takes far longer for a few percent
      image.baseName = lib.mkForce "eric-nixos-${host}-installer";
    };
  hosts = [
    "amd"
    "nvidia"
  ];
in
{
  flake.nixosConfigurations = lib.listToAttrs (
    map (host: {
      name = "${host}-installer";
      value = inputs.nixpkgs.lib.nixosSystem { modules = [ (installer host) ]; };
    }) hosts
  );
  perSystem =
    { system, ... }:
    {
      # Not `packages`: `nix flake check` evaluates those in full, and amd's opentunnel imports from a derivation.
      legacyPackages = lib.optionalAttrs (system == "x86_64-linux") (
        lib.listToAttrs (
          map (host: {
            name = "${host}-installer-iso";
            value = flake.nixosConfigurations."${host}-installer".config.system.build.isoImage;
          }) hosts
        )
      );
    };
}
