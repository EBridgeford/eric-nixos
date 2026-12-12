# One rule, enforced where both module trees can see the values: a program's state location is
# bound in the module and passed at its launch site, never set in a session environment.
#
# Why: the four environment channels below each reach a different set of processes, and none of
# them reaches all of the places a program starts from. `environment.variables` lands in
# /etc/profile (login shells only); `environment.sessionVariables` is delivered by PAM to the
# sessions that start after the change, and to the systemd user manager at its next start;
# `home.sessionVariables` is sourced by the user's login shells; `systemd.user.sessionVariables`
# goes to the user manager. None reaches a system unit, none reaches a shell that predates the
# switch, and none reaches a process the opencode unit launches (its MCP servers inherit the
# unit's environment: PATH and HOME, nothing else). So a variable put there tells some starts of
# a program one path and leaves the rest to fall back to a per-user default - a second store, no
# error. A flag in the unit or MCP command, or a path compiled into the package, reaches every
# start of that program or none.
#
# This file flags names a tool could use for a state location: exact names, tool prefixes, and the
# generic suffixes that catch the next tool nobody listed. Variables that are not state locations
# (SSH_AUTH_SOCK, EDITOR, PATH, NIX_PATH, ...) are fine and must stay fine.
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
  ];
  # Every name under a tool's prefix is that tool's business, named here or in a future version.
  prefixes = [
    "DULYNOTED_"
    "WHATSUP_"
  ];
  # The catch-all. They are paths, not devices or identities. If a legitimate variable ever ends in
  # one, narrow this list; do not add an exception.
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

  # One assertion per offending variable, so the message can name the channel and the variable and
  # nothing else: a combined list is harder to act on.
  nameAssertions =
    channel: names:
    map (name: {
      assertion = false;
      message = "state-env: ${channel} sets ${name}. Pass it at the launch site instead: a flag in the unit/MCP command, or a path built into the package; see README 'State and launch sites'.";
    }) (builtins.filter isStatePathVariable names);

  # Every channel is an attrset of names; only the names matter, never the values.
  channelAssertions =
    channels:
    lib.concatLists (
      lib.mapAttrsToList nameAssertions (builtins.mapAttrs (_: builtins.attrNames) channels)
    );

  # modules/hyprland.lua sets env variables in the compositor, which no NixOS option exposes, so
  # the names are read from the file text: every `hl.env("NAME", ...)` call, plus a plain substring
  # test for each exact name (in case a call is spaced in a way the pattern does not match).
  hyprlandLua = builtins.readFile ./hyprland.lua;
  hyprlandEnvNames = lib.unique (
    lib.flatten (
      map (m: if builtins.isList m then m else [ ]) (
        builtins.split ''hl\.env\("([A-Za-z0-9_]+)"'' hyprlandLua
      )
    )
    ++ builtins.filter (name: lib.hasInfix name hyprlandLua) exact
  );
in
{
  # The NixOS side: read the user's home-manager values from here, because the home-manager module
  # cannot see NixOS options (and its sessionVariables are the ones that matter for shells).
  flake.modules.nixos.workstation =
    { config, ... }:
    {
      assertions =
        channelAssertions {
          "environment.variables" = config.environment.variables;
          "environment.sessionVariables" = config.environment.sessionVariables;
          "home.sessionVariables" = config.home-manager.users.${meta.username}.home.sessionVariables;
          "systemd.user.sessionVariables" =
            config.home-manager.users.${meta.username}.systemd.user.sessionVariables;
        }
        ++ nameAssertions "modules/hyprland.lua (hl.env)" hyprlandEnvNames;
    };

  # nix-darwin has no environment.sessionVariables (checked by eval: `environment` has no such
  # attribute); its launchd agents get only the plist's EnvironmentVariables, which is a launch
  # site, not a session.
  flake.modules.darwin.macbook =
    { config, ... }:
    {
      assertions = channelAssertions {
        "environment.variables" = config.environment.variables;
        "home.sessionVariables" = config.home-manager.users.${meta.darwinUsername}.home.sessionVariables;
      };
    };
}
