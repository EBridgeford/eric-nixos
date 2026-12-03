# Headless OpenCode server so agents can attach to this machine over SSH.
# It binds 127.0.0.1 only, so no firewall port is opened: reach it through a
# tunnel, e.g. `ssh -L 4096:127.0.0.1:4096 <host>` and then point the client
# at http://127.0.0.1:4096.
{ config, inputs, ... }:
let
  inherit (config) meta;
  # Captured before the inner module's `config` shadows the flake-parts one.
  home = "/home/${meta.username}";
in
{
  flake.modules.nixos.opencode-server =
    { pkgs, ... }:
    let
      # OpenCode comes from nixpkgs master (the nixpkgs-unstable input), same as the user's copy in
      # modules/programs/ai.nix, so the server and client versions match.
      unstable = inputs.nixpkgs-unstable.legacyPackages.${pkgs.stdenv.hostPlatform.system};
    in
    {
      systemd.services.opencode-server = {
        description = "OpenCode headless server";
        wantedBy = [ "multi-user.target" ];
        after = [ "network-online.target" ];
        wants = [ "network-online.target" ];

        # Run as the user so agents see their projects, git identity and tools.
        # systemd appends /bin to every entry, so the profile dirs resolve to
        # /etc/profiles/per-user/<user>/bin and /run/current-system/sw/bin.
        path = [
          "/etc/profiles/per-user/${meta.username}"
          "/run/current-system/sw"
        ]
        ++ (with pkgs; [
          git
          bash
          coreutils
        ]);

        environment = {
          HOME = home;
        };

        serviceConfig = {
          User = meta.username;
          Group = "users";
          WorkingDirectory = home;
          ExecStart = "${unstable.opencode}/bin/opencode serve --hostname 127.0.0.1 --port 4096";

          # Put OPENCODE_PASSWORD=... in this file (the web UI's Basic auth user
          # is always `opencode`). Without it a random password is generated on
          # every start and logged, which makes reconnecting awkward. The leading
          # "-" means start anyway if the file does not exist.
          EnvironmentFile = "-${home}/.config/opencode/server.env";

          Restart = "on-failure";
          RestartSec = 5;

          # Light hardening only: the agent must still edit projects and run Bun,
          # so no ProtectHome/ProtectSystem=strict, MemoryDenyWriteExecute or
          # SystemCallFilter.
          # NoNewPrivileges is deliberately omitted: it would strip the passwordless
          # sudo rule from agent-rebuild.nix (sudo is exempt only while NNP is unset),
          # so an agent's `sudo -n nixos-agent-test` must keep working.
          PrivateTmp = true;
          ProtectKernelTunables = true;
          ProtectKernelModules = true;
          ProtectControlGroups = true;
          RestrictSUIDSGID = true;
          LockPersonality = true;
        };
      };
    };
}
