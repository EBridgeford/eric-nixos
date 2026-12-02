{
  flake.modules.homeManager.ai =
    { pkgs, ... }:
    {
      home.packages = [
        pkgs.opencode # 2.x on nixos-26.11
        pkgs.claude-code # unfree (allowed in modules/system/nix.nix); nixpkgs wrapper sets DISABLE_AUTOUPDATER=1
      ];
      # Want same-week releases instead of nixpkgs cadence? Add the
      # github:numtide/llm-agents.nix flake as an input and use its packages here.
      # Don't also install Claude Code with the native installer / npm: that copy
      # would shadow this one on PATH and self-update.
    };
}
