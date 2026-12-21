# dulynoted (https://github.com/EBridgeford/dulynoted): dictated notes in one local store, served as a page and
# over MCP, replicated over iroh. amd only. This file enables its three units, the CLI, and the MCP server OpenCode starts.
#
# Exposure: nothing is reachable until `dulynoted-tunnel setup` runs once by hand. Then the page and HTTP API answer at
# https://<route>.<id>.opentunnel.xyz; notes (/api/sync) need a paired device credential. HTTP is loopback-only, the sync
# port is firewalled with no peers, and MCP is stdio.
#
# One database, chosen by the build: `services.dulynoted.finalPackage` has its path compiled in (`defaultDb`), and the
# units, the CLI and the MCP server all exec that store path. A session variable would reach only some starts and make a
# second store silently. State lives in /var/lib/dulynoted and /var/lib/dulynoted-tunnel, never in this public repo.
# Setup and pairing are in the project's docs/deploy.md; update with `nix flake update dulynoted`.
{ config, inputs, ... }:
let
  inherit (config) meta;
in
{
  configurations.nixos.amd =
    { config, lib, ... }:
    let
      service = config.services.dulynoted;
    in
    {
      imports = [ inputs.dulynoted.nixosModules.default ];

      services.dulynoted = {
        enable = true;
        # One uid for the service, sync, `dulynoted mcp` and the shell: two owners would split the SQLite file and WAL.
        user = meta.username;
        dataDir = "/var/lib/dulynoted"; # outside /home, 0700; the package's compiled-in default is this directory
        bind = "127.0.0.1:8788"; # loopback only: the module asserts it
        tunnel.enable = true;
        sync = {
          # Up with no peers: it binds, dials nobody, answers nobody. Add endpoint ids (`dulynoted-sync id` on the
          # other machine) and openFirewall = true together, once a second machine exists.
          enable = true;
          peers = [ ];
          bind = "0.0.0.0:47810";
          discovery = "local";
          openFirewall = false;
        };
      };

      # The tunnel sends a PROXY v2 header; a mismatch with the server breaks every visitor, so the module asserts it.
      services.dulynoted-tunnel.proxyProtocol = "v2";

      # OpenCode's MCP server, on finalPackage so `mcp` opens the same store. No --tools flag: triage only (list, get,
      # changes, stats, mark handled, unhandle), so no add, edit or delete. Kept here, not in a shared module, because
      # it is amd-only and reads the NixOS service option.
      home-manager.sharedModules = [
        (
          { config, ... }:
          {
            opencode.settings.mcp.servers.dulynoted = {
              type = "local";
              command = [
                (lib.getExe' service.finalPackage "dulynoted")
                "mcp"
              ];
              cwd = config.home.homeDirectory;
              pool = true;
            };
          }
        )
      ];
    };

  # Reads the generated files, so the checks can't drift from what runs. Touches only small derivations and the
  # dulynoted build, never the system closure. (i) the MCP entry is `<finalPackage>/bin/dulynoted mcp`, no --db;
  # (ii) dulynoted.service execs that path with --db = defaultDb; (iii) defaultDb is ${dataDir}/notes.db;
  # (iv) the whatsup entry is `<whatsup> --profile <bound profile> mcp`.
  perSystem =
    {
      pkgs,
      lib,
      system,
      ...
    }:
    let
      host = config.flake.nixosConfigurations.amd.config;
      hm = host.home-manager.users.${meta.username};
      dulynoted = host.services.dulynoted;
    in
    {
      checks = lib.optionalAttrs (system == "x86_64-linux") {
        dulynoted-one-database =
          pkgs.runCommand "dulynoted-one-database"
            {
              nativeBuildInputs = [
                pkgs.jq
                pkgs.gnugrep
              ];
            }
            ''
              fail() { echo "dulynoted-one-database: $*" >&2; exit 1; }

              json=${hm.xdg.configFile."opencode/opencode.json".source}
              unit=${host.systemd.units."dulynoted.service".unit}/dulynoted.service
              exe=${lib.getExe' dulynoted.finalPackage "dulynoted"}
              db=${dulynoted.finalPackage.defaultDb}
              whatsup=${inputs.whatsup.packages.${system}.default}/bin/whatsup
              profile=${hm.xdg.dataHome}/whatsup

              [ "$db" = "${dulynoted.dataDir}/notes.db" ] ||
                fail "finalPackage.defaultDb is '$db', not ${dulynoted.dataDir}/notes.db"

              jq -e --arg exe "$exe" '.mcp.servers.dulynoted.command == [ $exe, "mcp" ]' "$json" > /dev/null ||
                fail "opencode.json: mcp.servers.dulynoted.command is $(jq -c '.mcp.servers.dulynoted.command' "$json"), not [ \"$exe\", \"mcp\" ]"

              # The module writes ExecStart with escapeShellArgs and nothing in it needs quoting, so word splitting is exact.
              set -- $(grep '^ExecStart=' "$unit" | cut -d= -f2-)
              [ "$1" = "$exe" ] || fail "dulynoted.service execs $1, not $exe"
              shift
              actual_db=
              while [ $# -gt 0 ]; do
                case "$1" in
                  --db) actual_db=$2; shift 2 ;;
                  *) shift ;;
                esac
              done
              [ "$actual_db" = "$db" ] ||
                fail "dulynoted.service passes --db '$actual_db', not finalPackage.defaultDb '$db'"

              jq -e --arg w "$whatsup" --arg p "$profile" \
                '.mcp.servers.whatsup.command[0:4] == [ $w, "--profile", $p, "mcp" ]' "$json" > /dev/null ||
                fail "opencode.json: mcp.servers.whatsup.command is $(jq -c '.mcp.servers.whatsup.command' "$json"), not [ \"$whatsup\", \"--profile\", \"$profile\", \"mcp\", ... ]"

              touch $out
            '';
      };
    };
}
