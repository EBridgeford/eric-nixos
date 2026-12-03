# Dev tooling: comma (run any nixpkgs binary ad hoc), nix-index command-not-found
# suggestions backed by a prebuilt weekly index, and rootless Podman.
{ inputs, ... }:
{
  flake.modules.nixos.dev-tools = _: {
    imports = [ inputs.nix-index-database.nixosModules.nix-index ];

    # Prebuilt weekly index from the nix-index-database flake input, so nothing
    # is indexed locally (no `nix-index` run over the store after every update).
    programs.nix-index.enable = true;
    programs.nix-index.enableBashIntegration = true; # missing command -> suggested package, via bash's command_not_found_handle
    # The nix-index module asserts this is off: both hook bash's
    # command_not_found_handle. Flake nixpkgs has no programs.sqlite anyway.
    programs.command-not-found.enable = false;

    # comma: run any nixpkgs binary without installing it, e.g. `, cowsay`.
    programs.nix-index-database.comma.enable = true;

    # Rootless Podman plus a `docker` CLI alias. No group membership needed:
    # rootless uses /etc/subuid + /etc/subgid. users-groups sets
    # autoSubUidGidRange = true for normal users, and activation then allocates
    # the 65536-id range; the `podman` group is only for the rootful dockerSocket.
    virtualisation.podman = {
      enable = true;
      dockerCompat = true;
      defaultNetwork.settings.dns_enabled = true; # container DNS via aardvark-dns
    };
  };
}
