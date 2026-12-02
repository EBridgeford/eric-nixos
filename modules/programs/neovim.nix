# Neovim: Nix provides the binary + every external tool the config needs.
# The config itself stays a plain git checkout of github:EBridgeford/nvim at
# ~/.config/nvim (writable, so vim.pack can update nvim-pack-lock.json and
# the same repo keeps working on macOS). Home-manager only clones it if missing.
#
# programs.neovim is intentionally NOT enabled: since HM 26.05 it writes
# ~/.config/nvim/init.lua itself, which would fight the checkout.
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
        ty
        ruff
        rust-analyzer
        lua-language-server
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
