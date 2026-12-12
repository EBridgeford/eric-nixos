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
        # notes.db and sync.key: 0700, outside /home, the only writable path of both units.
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

      # OpenCode's MCP server. `mcp` with no --tools flag is the triage level - list, get, changes,
      # stats, mark handled, unhandle - so add, edit and delete do not exist for this agent.
      home-manager.sharedModules = [
        ({ config, ... }: {
          opencode.settings.mcp.servers.dulynoted = {
            type = "local";
            command = [
              (lib.getExe' service.package "dulynoted")
              "--db"
              "${service.dataDir}/notes.db"
              "mcp"
            ];
            cwd = config.home.homeDirectory;
            pool = true;
          };
        })
      ];
    };
}
