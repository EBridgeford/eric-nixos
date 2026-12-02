# Neovim: Nix provides the binary + every external tool the config needs.
# The config itself stays a plain git checkout of github:EBridgeford/nvim at
# ~/.config/nvim (writable, so vim.pack can update nvim-pack-lock.json and
# the same repo keeps working on macOS). Home-manager only clones it if missing.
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
      # upstream static binary until nixpkgs has ty >= 1.0
      ty =
        if lib.versionAtLeast pkgs.ty.version "1.0.0" then
          pkgs.ty
        else
          pkgs.stdenvNoCC.mkDerivation {
            pname = "ty";
            version = "1.0.0";
            src = pkgs.fetchurl {
              url = "https://github.com/astral-sh/ty/releases/download/1.0.0/ty-x86_64-unknown-linux-musl.tar.gz";
              hash = "sha256-epNDWcanEV8OTKLDY0s4XsHvCHum1/B7hNLmqyJAqIQ=";
            };
            installPhase = "install -Dm755 ty $out/bin/ty";
            meta.mainProgram = "ty";
          };
    in
    {
      home.packages = with pkgs; [
        neovim # 0.12.x - required by vim.pack and nvim-treesitter (main)
        # nvim-treesitter main compiles parsers: needs tree-sitter CLI, a C compiler, curl, tar
        tree-sitter
        gcc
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
      ];

      home.activation.cloneNvimConfig = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        nvim_dir="${config.xdg.configHome}/nvim"
        if [ ! -e "$nvim_dir" ]; then
          run ${pkgs.git}/bin/git clone ${meta.nvimRepo} "$nvim_dir" \
            || echo "nvim config clone failed (offline?); run: git clone ${meta.nvimRepo} $nvim_dir"
        fi
      '';
    };
}
