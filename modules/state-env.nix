# A program's state location is bound in its module and passed at its launch site, never in a session environment.
# This file flags such names in every channel that could carry one.
#
# Why: each environment channel reaches different processes, and none reaches all of them. environment.variables
# (login shells), environment.sessionVariables and home/systemd sessionVariables (only starts after the change), and
# none reaches a system unit, a pre-existing shell, or the opencode unit's MCP servers (PATH and HOME only). A variable
# there gives some starts one path and the rest a per-user default: a second store, with no error. A flag in the unit
# or MCP command, or a path built into the package, reaches every start or none.
#
# Flagged by exact name, tool prefix, or generic suffix, so the next tool nobody listed is caught. Names that are not
# state locations (SSH_AUTH_SOCK, EDITOR, PATH, NIX_PATH, ...) must stay fine.
{ config, lib, ... }:
let
  inherit (config) meta;

  exact = [
    "XDG_DATA_HOME"
    "XDG_CONFIG_HOME"
    "XDG_STATE_HOME"
    "XDG_CACHE_HOME"
    "INBOX_PROFILE"
    "OPENCODE_DB"
    "OPENCODE_CONFIG_DIR"
    "OPENCODE_BROWSER_HOME"
    "CLAUDE_CONFIG_DIR"
    "OPENTUNNEL_PROFILE"
    "FORGE_HOME"
    "FORGE_STORE"
  ];
  # Every name under a tool's prefix is that tool's, named here or in a later version.
  prefixes = [
    "DULYNOTED_"
    "WHATSUP_"
  ];
  # The catch-all: these are paths, not devices or identities. If a legitimate variable ends in one, narrow the
  # list; do not add an exception.
  suffixes = [
    "_DB"
    "_DATA_DIR"
    "_STATE_DIR"
    "_PROFILE"
  ];

  isStatePathVariable =
    name:
    lib.elem name exact
    || lib.any (prefix: lib.hasPrefix prefix name) prefixes
    || lib.any (suffix: lib.hasSuffix suffix name) suffixes;

  # One assertion per offending variable, so each message names only the channel and the variable.
  nameAssertions =
    channel: names:
    map (name: {
      assertion = false;
      message = "state-env: ${channel} sets ${name}. Pass it at the launch site instead: a flag in the unit/MCP command, or a path built into the package; see README 'State and launch sites'.";
    }) (builtins.filter isStatePathVariable names);

  # Each channel is an attrset; only its names matter, never the values.
  channelAssertions =
    channels:
    lib.concatLists (
      lib.mapAttrsToList nameAssertions (builtins.mapAttrs (_: builtins.attrNames) channels)
    );

  # niri.kdl can set compositor variables no NixOS option exposes, so their names come from the file: the first word
  # of every line in an `environment { }` block, plus a substring test for each exact name in case one is spaced oddly.
  niriKdl = builtins.readFile ./niri.kdl;
  environmentBlocks = lib.concatMap (m: lib.optionals (builtins.isList m) m) (
    builtins.split "environment[[:space:]]*[{]([^}]*)[}]" niriKdl
  );
  niriEnvNames = lib.unique (
    lib.concatMap (
      line:
      let
        name = builtins.match "[[:space:]]*\"?([A-Za-z0-9_]+).*" line;
      in
      lib.optionals (name != null) name
    ) (lib.concatMap (lib.splitString "\n") environmentBlocks)
    ++ builtins.filter (name: lib.hasInfix name niriKdl) exact
  );
in
{
  # NixOS side: the home-manager values are read here, because the HM module can't see NixOS options.
  flake.modules.nixos.workstation =
    { config, ... }:
    let
      hm = config.home-manager.users.${meta.username};
    in
    {
      assertions =
        channelAssertions {
          "environment.variables" = config.environment.variables;
          "environment.sessionVariables" = config.environment.sessionVariables;
          "home.sessionVariables" = hm.home.sessionVariables;
          "systemd.user.sessionVariables" = hm.systemd.user.sessionVariables;
        }
        ++ nameAssertions "modules/niri.kdl (environment)" niriEnvNames;
    };

  # nix-darwin has no environment.sessionVariables; launchd agents get only the plist's EnvironmentVariables, a launch site.
  flake.modules.darwin.macbook =
    { config, ... }:
    {
      assertions = channelAssertions {
        "environment.variables" = config.environment.variables;
        "home.sessionVariables" = config.home-manager.users.${meta.darwinUsername}.home.sessionVariables;
      };
    };
}
