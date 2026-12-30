# HushMic's noise suppressor (https://github.com/Fovty/HushMic) as a LADSPA plugin, without its app: DPDFNet, run on the
# CPU by its authors' own C runtime. ONNX Runtime, the fallback for CPUs without AVX2 and FMA, is left out.
{
  fetchurl,
  lib,
  rustPlatform,
  src,
  version,
}:
let
  # The commit HushMic's scripts/setup-assets.sh downloads from; the plugin refuses weights that do not match its code.
  weights =
    model: hash:
    fetchurl {
      url = "https://raw.githubusercontent.com/ceva-ip/DPDFNet/afa8292f3b8083c3daadd06dbcfe4ff877dd3172/optimized_inference/models/${model}/weights.f32";
      inherit hash;
    };
  quality = weights "dpdfnet8_48khz_hr" "sha256-Wlu2eoYZCQxU3CeTU2/oE/44EjsjbURfNDOq/jB1Up0=";
  light = weights "dpdfnet2_48khz_hr" "sha256-y3JIuPzL/3sy8lTsLtAGHmBFFLLM2Y2ZfNCBqHZCTns="; # used when the CPU is short
in
rustPlatform.buildRustPackage {
  pname = "hushmic-ladspa";
  inherit src version;
  cargoHash = "sha256-uI9oaKpouSXP5fq6OVg2V6x4x+k1BF+jt1vfSSfQyRI="; # changes with the pin
  buildAndTestSubdir = "crates/dpdfnet-ladspa";
  # The unit tests; the others need audio fixtures and ONNX models that are not in the source.
  cargoTestFlags = [ "--lib" ];
  env = {
    HUSHMIC_BUILD_MODEL = "${placeholder "out"}/share/hushmic/models/dpdfnet8_48khz_hr.onnx"; # finds the weights beside it
    HUSHMIC_BUILD_DYLIB = "/no-onnxruntime";
  };
  postInstall = ''
    mkdir -p $out/lib/ladspa $out/share/hushmic/models
    mv $out/lib/libdpdfnet_ladspa.so $out/lib/ladspa/
    rm -f $out/lib/libdpdfnet_ladspa.rlib
    cp ${quality} $out/share/hushmic/models/dpdfnet8_48khz_hr.weights.f32
    cp ${light} $out/share/hushmic/models/dpdfnet2_48khz_hr.weights.f32
  '';
  meta = {
    description = "Real-time microphone noise suppression (DPDFNet) as a LADSPA plugin";
    homepage = "https://github.com/Fovty/HushMic";
    license = with lib.licenses; [
      mit
      asl20
    ];
    platforms = [ "x86_64-linux" ];
  };
}
