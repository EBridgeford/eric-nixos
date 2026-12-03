{ inputs, ... }:
{
  flake.modules.homeManager.ai =
    { pkgs, ... }:
    let
      unstable = inputs.nixpkgs-unstable.legacyPackages.${pkgs.stdenv.hostPlatform.system};
    in
    {
      home.packages = [
        # OpenCode comes from nixpkgs master (see flake.nix; may build locally if not yet cached).
        # Refresh it alone with `nix flake update nixpkgs-unstable`; the daily
        # update-flake-lock PR also bumps it.
        # llm-agents.nix was avoided because it tracked the 1.x line.
        # github:anomalyco/opencode was tried for same-day releases but its flake's
        # node_modules hash is not kept up to date, so it fails to build.
        unstable.opencode
        pkgs.claude-code # unfree (allowed in modules/system/nix.nix); nixpkgs wrapper sets DISABLE_AUTOUPDATER=1
      ];
      # Don't also install Claude Code with the native installer / npm: that copy
      # would shadow this one on PATH and self-update.
    };
}
