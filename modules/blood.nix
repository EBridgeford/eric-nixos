# Blood (https://github.com/anomalyco/blood): the language's compiler, test runner and language server
# (`blood lsp`, used by the Neovim config), from the prebuilt release archives.
# The archives are tack fixed pins (tack update blood-linux blood-darwin); the URLs and hashes live in
# .tack/pins.toml and .tack/pins.lock.json. The archives have no top-level directory, so their pins use
# unpack = "file": tack's unpack = "tarball" (builtin:unpack-channel) rejects more than one top-level entry.
# Nix owns this toolchain: `blood update` and install.sh write ~/.blood, which this package never reads
# for itself (a project that pins another compiler version still has Blood fetch that one there).
{ inputs, lib, ... }:
let
  # Both platform pins carry the same release tag; a half-finished update must not mix compiler versions.
  version = inputs._meta.blood-linux.version;
  darwinVersion = inputs._meta.blood-darwin.version;
  sameVersion =
    if version == darwinVersion then
      true
    else
      throw "blood pins are out of sync (blood-linux ${version}, blood-darwin ${darwinVersion}); run `tack update blood-linux blood-darwin`";
  sources = {
    x86_64-linux = inputs.blood-linux;
    aarch64-darwin = inputs.blood-darwin;
  };
  mkBlood =
    pkgs:
    let
      src =
        assert sameVersion;
        sources.${pkgs.stdenv.hostPlatform.system};
    in
    pkgs.stdenvNoCC.mkDerivation {
      pname = "blood";
      inherit version src;
      sourceRoot = ".";
      # The pin's store path is named after the pin (no .tar.gz), so the default unpackPhase cannot detect
      # the archive format; extract the pinned file directly.
      unpackPhase = ''
        runHook preUnpack
        tar --no-same-owner -xzf ${src}
        runHook postUnpack
      '';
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
