# whatsup (https://github.com/EBridgeford/whatsup): calendar events from Google and CalDAV accounts in
# a local store, served to agents over MCP. This file is all of it except the flake input, which has
# to be in flake.nix. Linux only for now. Update with `nix flake update whatsup` after pushing there.
{ inputs, ... }:
{
  flake.modules.homeManager.cli =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      whatsup = inputs.whatsup.packages.${pkgs.stdenv.hostPlatform.system}.default;
    in
    {
      config = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
        # whatsup (accounts, sync, mcp) and whatsupctl (read-only queries)
        home.packages = [ whatsup ];

        # "opencode" is the client name `whatsup agents allow` grants event creation to; it stays off
        # until a person runs that in a terminal.
        opencode.settings.mcp.servers.whatsup = {
          type = "local";
          command = [
            (lib.getExe whatsup)
            "mcp"
            "--client"
            "opencode"
          ];
          cwd = config.home.homeDirectory;
          pool = true;
        };
      };
    };
}
