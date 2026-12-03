# Neovim: Nix provides the binary + every external tool the config needs.
# The config itself stays a plain git checkout of github:EBridgeford/nvim at
# ~/.config/nvim (writable, so vim.pack can update nvim-pack-lock.json and
# the same repo keeps working on macOS: the package list and the pinned ty
# binary are per-system, and treesitter builds use Xcode CLT cc there).
# Home-manager only clones it if missing.
#
# programs.neovim is intentionally NOT enabled: since HM 26.05 it writes
# ~/.config/nvim/init.lua itself, which would fight the checkout.
#
# The nvim config pins nixd's nixpkgs/home-manager revs to this flake.lock
# (init.lua "nixd" block); bump them together after 'nix flake update'.
{
  config,
  ...
}:
let
  inherit (config) meta;
in
{
  flake.modules.homeManager.neovim =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      # Upstream static binary until nixpkgs has ty >= 1.0, pinned per system.
      tySources = {
        x86_64-linux = {
          url = "https://github.com/astral-sh/ty/releases/download/1.0.0/ty-x86_64-unknown-linux-musl.tar.gz";
          hash = "sha256-epNDWcanEV8OTKLDY0s4XsHvCHum1/B7hNLmqyJAqIQ=";
        };
        aarch64-darwin = {
          url = "https://github.com/astral-sh/ty/releases/download/1.0.0/ty-aarch64-apple-darwin.tar.gz";
          hash = "sha256-Eo8RcE+WGbbbBSH4+EjojNsPF60NVbIDUaCou9VPvo0=";
        };
      };
      tySystem = pkgs.stdenv.hostPlatform.system;
      ty =
        if lib.versionAtLeast pkgs.ty.version "1.0.0" then
          pkgs.ty
        else if !(tySources ? ${tySystem}) then
          throw "ty 1.0.0: no pinned upstream tarball for ${tySystem}; add it to tySources in modules/programs/neovim.nix"
        else
          pkgs.stdenvNoCC.mkDerivation {
            pname = "ty";
            version = "1.0.0";
            src = pkgs.fetchurl tySources.${tySystem};
            # Both tarballs ship a flat ty binary at the archive root.
            installPhase = "install -Dm755 ty $out/bin/ty";
            meta.mainProgram = "ty";
          };
    in
    {
      home.packages =
        with pkgs;
        [
          neovim # 0.12.x - required by vim.pack and nvim-treesitter (main)
          # nvim-treesitter main compiles parsers: needs tree-sitter CLI, a C compiler, curl, tar
          tree-sitter
          gnumake
          curl
          gnutar
          # fzf-lua
          ripgrep
          fd
          # servers enabled via vim.lsp.enable() in init.lua
          ty # 1.0.0 (see let-binding above)
          ruff
          rust-analyzer
          lua-language-server
          # Bash LSP + lint + format
          bash-language-server
          shellcheck
          shfmt
          # rust_analyzer shell-outs: cargo metadata, rustfmt, cargo clippy
          cargo
          rustc
          rustfmt
          clippy
          # Nix LSP + formatter (matches treefmt)
          nixd
          nixfmt
        ]
        # A C compiler for nvim-treesitter: GNU gcc on Linux, Xcode CLT
        # (/usr/bin/cc, already installed) on macOS. Never put a GNU gcc as
        # "cc" on PATH on darwin: it breaks native parser builds.
        ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [ pkgs.gcc ];

      home.activation.cloneNvimConfig = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        nvim_dir="${config.xdg.configHome}/nvim"
        if [ ! -e "$nvim_dir" ]; then
          run ${pkgs.git}/bin/git clone ${meta.nvimRepo} "$nvim_dir" \
            || echo "nvim config clone failed (offline?); run: git clone ${meta.nvimRepo} $nvim_dir"
        fi
      '';
    };
}
