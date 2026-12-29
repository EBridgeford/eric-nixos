# Blood (https://github.com/anomalyco/blood): the language's compiler, test runner and language server
# (`blood lsp`, used by the Neovim config), from the prebuilt release archives. Bump the version and both
# hashes together (SHA256SUMS.txt on the release page; `nix hash convert --to sri <hex>`).
# Nix owns this toolchain: `blood update` and install.sh write ~/.blood, which this package never reads
# for itself (a project that pins another compiler version still has Blood fetch that one there).
{ lib, ... }:
let
  version = "0.0.26";
  sources = {
    x86_64-linux = {
      asset = "linux-x86_64";
      hash = "sha256-SNhVlUCDERKuNdVpnbmQ7sUXZWbu6OOsKVBf005iweY=";
    };
    aarch64-darwin = {
      asset = "macos-arm64";
      hash = "sha256-0FepiXMal11o2jIqXO5Ua3Lf9aBVOumn3wvzzb4r8Cg=";
    };
  };
  mkBlood =
    pkgs:
    let
      src = sources.${pkgs.stdenv.hostPlatform.system};
    in
    pkgs.stdenvNoCC.mkDerivation {
      pname = "blood";
      inherit version;
      src = pkgs.fetchurl {
        url = "https://github.com/anomalyco/blood/releases/download/v${version}/blood-${version}-${src.asset}.tar.gz";
        inherit (src) hash;
      };
      sourceRoot = ".";
      nativeBuildInputs = [ pkgs.makeWrapper ];
      dontConfigure = true;
      dontBuild = true;
      # Install the archive byte for byte. Blood keys its bundled standard library (std-store/, found
      # beside the binary) by a digest of its own executable image, so patchelf/strip turn every check
      # into "the K2 sysroot manifest does not match this compiler". On NixOS the unpatched glibc binary
      # runs through nix-ld (programs.nix-ld in system.nix).
      dontFixup = true;
      # Blood links native code with Clang 16+ and ld.lld (GNU ld fails `blood run`/`test` on a TLS
      # mismatch): nixpkgs' pair goes at the end of PATH, so tools already on PATH (or BLOOD_CC) still win.
      installPhase = ''
        runHook preInstall
        mkdir -p $out/libexec/blood $out/bin
        cp -r . $out/libexec/blood
        for exe in blood blood-dev; do
          [ -e $out/libexec/blood/$exe ] || continue
          makeWrapper $out/libexec/blood/$exe $out/bin/$exe --suffix PATH : ${
            lib.makeBinPath [
              pkgs.llvmPackages.clang
              pkgs.llvmPackages.lld
            ]
          }
        done
        runHook postInstall
      '';
      meta = {
        description = "Blood language compiler, test runner and language server";
        homepage = "https://github.com/anomalyco/blood";
        license = lib.licenses.mit;
        sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
        platforms = builtins.attrNames sources;
        mainProgram = "blood";
      };
    };
in
{
  perSystem =
    { pkgs, ... }:
    {
      packages.blood = mkBlood pkgs; # nix run .#blood -- --help
    };

  flake.modules.homeManager.cli =
    { pkgs, ... }:
    {
      home.packages = [ (mkBlood pkgs) ];
    };
}
