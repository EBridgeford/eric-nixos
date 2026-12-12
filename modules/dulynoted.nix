# dulynoted (https://github.com/EBridgeford/dulynoted): dictated notes in one local store, served
# as a page and over MCP, replicated over iroh to other machines. amd only, so nvidia and the Mac
# are untouched. This file turns on the three units (dulynoted.service, dulynoted-sync.service,
# dulynoted-tunnel.service), the CLI, and the MCP server OpenCode starts.
#
# Reachable from the public internet: nothing, until a person runs `dulynoted-tunnel setup` once.
# After that, the HTTP API and page answer at https://<route>.<id>.opentunnel.xyz. Reading or
# changing notes (/api/sync) needs a paired device credential. The page shell, its static files,
# /healthz and POST /api/pair (which redeems a one-time pairing code, rate-limited) answer anyone
# who knows the address. Not reachable: HTTP listens on loopback only, the sync UDP port is
# bound but firewalled and has no peers, and MCP is stdio only.
#
# How the database is found: by the build, not by a flag or a variable. The module's read-only
# `services.dulynoted.finalPackage` is its package with the database path compiled in
# (`defaultDb`), and it is the only dulynoted on the machine: both units, the CLI in the user's
# shell (the module installs finalPackage in environment.systemPackages) and the MCP server below
# exec the same store path, so each opens /var/lib/dulynoted/notes.db with no --db and with
# nothing in any session environment. A variable would reach only the shells that inherited it,
# and a process started before the last switch - or by a service that never saw it - would
# resolve a per-user path and silently make a second store.
#
# State and secrets live in /var/lib/dulynoted (notes.db with the hashed device credentials,
# sync.key) and /var/lib/dulynoted-tunnel (relay token, TLS key, route name): directories 0700,
# owned by the user, created at runtime, never in the Nix store. None of them is in this file, and
# nothing secret belongs in it: the repo is public and the store is world-readable. The manual
# steps are not here either - `dulynoted-tunnel setup` and pairing a device, both in the project's
# docs/deploy.md. Update with `nix flake update dulynoted`.
{ config, inputs, ... }:
let
  inherit (config) meta;
in
{
  configurations.nixos.amd =
    { config, lib, ... }:
    let
      # The NixOS-side values the OpenCode entry needs; the home-manager module cannot read them.
      service = config.services.dulynoted;
    in
    {
      imports = [ inputs.dulynoted.nixosModules.default ];

      services.dulynoted = {
        enable = true;
        # The one uid that opens the store: service, sync daemon, `dulynoted mcp` and the user's
        # shell all run as this user, or the SQLite file and its WAL end up with two owners.
        user = meta.username;
        # notes.db and sync.key: 0700, outside /home, the only writable path of both units. The
        # package's compiled-in default is this same directory; the module asserts they agree.
        dataDir = "/var/lib/dulynoted";
        # Loopback only; the module's assertion refuses any other address.
        bind = "127.0.0.1:8788";
        tunnel.enable = true;
        sync = {
          # Stays up with no peers: `run` binds, dials nothing and answers nobody.
          enable = true;
          # Endpoint ids are public keys, printed by `dulynoted-sync id` on the other machine. Add
          # them here, and set openFirewall = true, when a second machine exists; with an empty
          # list the daemon dials nobody and accepts nobody.
          peers = [ ];
          bind = "0.0.0.0:47810";
          discovery = "local";
          openFirewall = false;
        };
      };

      # The tunnel sends a PROXY header and `dulynoted serve` reads it: services.dulynoted.proxyProtocol
      # follows this, and the module's assertion fails the build on a mismatch, which would break
      # every visitor connection.
      services.dulynoted-tunnel.proxyProtocol = "v2";

      # OpenCode's MCP server. finalPackage is the build that carries the database path, so `mcp`
      # opens the store the units serve with no --db: the location exists once, in that build.
      # `mcp` with no --tools flag is the triage level - list, get, changes, stats, mark handled,
      # unhandle - so add, edit and delete do not exist for this agent.
      home-manager.sharedModules = [
        ({ config, ... }: {
          opencode.settings.mcp.servers.dulynoted = {
            type = "local";
            command = [
              (lib.getExe' service.finalPackage "dulynoted")
              "mcp"
            ];
            cwd = config.home.homeDirectory;
            pool = true;
          };
        })
      ];
    };

  # The generated opencode.json, the generated unit and the values behind them are plain files and
  # strings, so this reads them instead of trusting the modules to keep their copies in step. It
  # touches only small derivations (the JSON, one unit file) plus the dulynoted build the path is
  # a property of - never the system closure:
  #  (i)   the dulynoted MCP entry is exactly `<finalPackage>/bin/dulynoted mcp`, no --db;
  #  (ii)  dulynoted.service execs that same store path and its --db is finalPackage.defaultDb;
  #  (iii) finalPackage.defaultDb is ${dataDir}/notes.db;
  #  (iv)  the whatsup entry starts `<whatsup> --profile <the bound profile> mcp`: the other MCP
  #        server that resolves its store from a flag, and the one place its argv could drift.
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

              # (iii) the compiled-in default is the file the units serve.
              [ "$db" = "${dulynoted.dataDir}/notes.db" ] ||
                fail "finalPackage.defaultDb is '$db', not ${dulynoted.dataDir}/notes.db"

              # (i) the MCP entry is the same build, with the path in it and no --db.
              jq -e --arg exe "$exe" '.mcp.servers.dulynoted.command == [ $exe, "mcp" ]' "$json" > /dev/null ||
                fail "opencode.json: mcp.servers.dulynoted.command is $(jq -c '.mcp.servers.dulynoted.command' "$json"), not [ \"$exe\", \"mcp\" ]"

              # (ii) the unit execs the same store path; the module writes the argv through
              # escapeShellArgs and nothing in it needs quoting, so word splitting is exact.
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

              # (iv) whatsup: the global flag before the command, one profile, from the module's
              # binding (xdg.dataHome/whatsup - the directory in use, so nothing moves).
              jq -e --arg w "$whatsup" --arg p "$profile" \
                '.mcp.servers.whatsup.command[0:4] == [ $w, "--profile", $p, "mcp" ]' "$json" > /dev/null ||
                fail "opencode.json: mcp.servers.whatsup.command is $(jq -c '.mcp.servers.whatsup.command' "$json"), not [ \"$whatsup\", \"--profile\", \"$profile\", \"mcp\", ... ]"

              touch $out
            '';
      };
    };
}
