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
      # The store whatsup already uses (its default: ${XDG_DATA_HOME:-$HOME/.local/share}/whatsup),
      # bound once here and passed at the one place this repo starts it. No data moves.
      profile = "${config.xdg.dataHome}/whatsup";
    in
    {
      config = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
        # whatsup (accounts, sync, mcp) and whatsupctl (read-only queries)
        home.packages = [ whatsup ];

        # "opencode" is the client name `whatsup agents allow` grants event creation to; it stays off
        # until a person runs that in a terminal.
        #
        # --profile: the MCP server is a child of opencode.service, whose environment holds HOME and
        # PATH and nothing else, so an unset XDG_DATA_HOME would let it resolve a different
        # directory and create a second store (whatsup mkdirs and, on a schema mismatch, replaces the
        # database). The flag removes that resolution entirely. It is a global option and must come
        # before `mcp` (apps/whatsup/src/cli.rs).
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
