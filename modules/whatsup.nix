# whatsup (https://github.com/EBridgeford/whatsup): calendar events from Google and CalDAV accounts, in a local
# store, served to agents over MCP. Linux only. The flake input is in flake.nix; update with `nix flake update whatsup`.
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
      # whatsup's default store, bound once here and passed at the one place this repo starts it. No data moves.
      profile = "${config.xdg.dataHome}/whatsup";
    in
    {
      config = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
        home.packages = [ whatsup ]; # whatsup (accounts, sync, mcp) and whatsupctl (read-only queries)

        # "opencode" is the client name `whatsup agents allow` grants event creation to; it stays off until a person
        # runs that in a terminal. --profile must come before `mcp`. The MCP server is a child of opencode.service,
        # whose environment has only HOME and PATH: without the flag, an unset XDG_DATA_HOME would open a second
        # store (whatsup mkdirs it, and replaces the database on a schema mismatch).
        opencode.settings.mcp.servers.whatsup = {
          type = "local";
          command = [
            (lib.getExe whatsup)
            "--profile"
            profile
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
