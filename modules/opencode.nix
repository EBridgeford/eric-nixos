# OpenCode's configuration files: the orchestration set in ../opencode and the generated opencode.json.
# Other modules add their MCP servers and permissions through `opencode.settings` (crypt.nix,
# whatsup.nix, and browse in home.nix).
{
  flake.modules.homeManager.cli =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      json = pkgs.formats.json { };
    in
    {
      # opencode.json as one value every module can add to: attribute sets merge, lists concatenate
      # (`lib.mkAfter` puts a module's entries last), and two modules setting the same leaf is an error.
      options.opencode.settings = lib.mkOption {
        inherit (json) type;
        default = { };
        description = "Contents of ~/.config/opencode/opencode.json.";
      };

      config = {
        # OpenCode orchestration: Fable orchestrator fanning out to DeepSeek workers (see opencode/).
        xdg.configFile."opencode/agents".source = ../opencode/agents;
        xdg.configFile."opencode/commands".source = ../opencode/commands;
        xdg.configFile."opencode/skills".source = ../opencode/skills;
        xdg.configFile."opencode/AGENTS.md".source = ../opencode/AGENTS.md;
        # Orchestration depends on these experimental flags and the DeepSeek `general` model, so they live
        # in the repo. Both service files stay unmanaged on purpose: ~/.config/opencode/service.json is
        # the port and password, ~/.local/state/opencode/service.json the running server's registration.
        # MCP servers are added by the modules that package them, not in the file: they need store
        # paths and this host's home.
        opencode.settings = lib.importJSON ../opencode/opencode.json;
        xdg.configFile."opencode/opencode.json".source =
          json.generate "opencode.json" config.opencode.settings;
      };
    };
}
