# Bootstrap installer ISO for `amd`: boot it, run `install-amd` (online install).
{ config, inputs, ... }: {
  flake.nixosConfigurations.amd-installer = inputs.nixpkgs.lib.nixosSystem {
    modules = [
      ({ modulesPath, pkgs, ... }: {
        imports = [ "${modulesPath}/installer/cd-dvd/installation-cd-minimal.nix" ];
        nixpkgs.hostPlatform = "x86_64-linux";
        nix.settings.experimental-features = [
          "nix-command"
          "flakes"
        ];
        environment.systemPackages = [
          pkgs.git
          (pkgs.writeShellApplication {
            name = "install-amd";
            runtimeInputs = [
              pkgs.git
              pkgs.coreutils
            ];
            text = ''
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
          })
        ];
        image.baseName = inputs.nixpkgs.lib.mkForce "eric-nixos-amd-installer";
        services.getty.helpLine = inputs.nixpkgs.lib.mkAfter ''

          To install the amd desktop (ERASES the chosen disk):
          connect to the network (nmtui), then run: install-amd
        '';
      })
    ];
  };
  perSystem = { system, ... }: {
    packages = inputs.nixpkgs.lib.optionalAttrs (system == "x86_64-linux") {
      amd-installer-iso = config.flake.nixosConfigurations.amd-installer.config.system.build.isoImage;
    };
  };
}
