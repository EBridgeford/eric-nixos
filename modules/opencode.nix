# OpenCode's configuration files: the orchestration set in ../opencode and the generated opencode.json.
# Other modules add their MCP servers and permissions through `opencode.settings` (crypt.nix,
# whatsup.nix, and browse in home.nix). Also opencode-native, the preview client (off by default).
{ inputs, ... }:
let
  # opencode-native (https://github.com/anomalyco/opencode/releases, tags cli-rs-v*): a preview
  # terminal client written in Rust for the same background server. A release is the client plus the
  # opencode server it was built against (`opencode.version` in the tarball). The package below
  # keeps only the client and puts the Nix opencode, the one the background service runs, in the
  # bundled server's place: when the client sees an older server running it restarts the server with
  # the opencode beside it, which would otherwise be a second, unmanaged server. Pinned; bump the
  # version, nativeServerVersion and both hashes (SRI of the release's SHA256SUMS) together.
  nativeVersion = "0.1.0-preview.6";
  nativeServerVersion = "2.5.1";
  nativeSources = {
    x86_64-linux.target = "x86_64-unknown-linux-gnu";
    x86_64-linux.hash = "sha256-NCU2wL7gr20gZbFUlMkoSStk8d3RZR8FpYpJ45C9SI4=";
    aarch64-darwin.target = "aarch64-apple-darwin";
    aarch64-darwin.hash = "sha256-aJLPKvcCCdStnNK+ppFRazk++76YsNd1rOlLqPXPKis=";
  };
in
{
  flake.modules.homeManager.cli =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      json = pkgs.formats.json { };
      inherit (pkgs.stdenv.hostPlatform) system isLinux;
      # Same nixpkgs-master OpenCode as modules/home.nix and the service, so client and server match.
      master = inputs.nixpkgs-master.legacyPackages.${system};
      native = pkgs.stdenv.mkDerivation {
        pname = "opencode-native";
        version = nativeVersion;
        src = pkgs.fetchurl {
          url = "https://github.com/anomalyco/opencode/releases/download/cli-rs-v${nativeVersion}/opencode-native-${nativeVersion}-${nativeSources.${system}.target}.tar.gz";
          inherit (nativeSources.${system}) hash;
        };
        nativeBuildInputs = [ pkgs.makeBinaryWrapper ] ++ lib.optionals isLinux [ pkgs.autoPatchelfHook ];
        # Loaded with dlopen, not linked, so autoPatchelf can't find them: sound, the Wayland and X11
        # clipboards, and the database of the Zed integration.
        runtimeDependencies = lib.optionals isLinux (
          with pkgs;
          [
            alsa-lib
            libpulseaudio
            sqlite
            wayland
            libxcb
          ]
        );
        dontStrip = true; # a prebuilt release binary
        installPhase = ''
          runHook preInstall
          dir=$out/libexec/opencode-native
          install -Dm755 opencode-native $dir/opencode-native
          # The client finds its server as `opencode` beside it and reads its version from opencode.version.
          ln -s ${lib.getExe master.opencode} $dir/opencode
          printf '%s\n' ${master.opencode.version} > $dir/opencode.version
          install -Dm644 LICENSE THIRD-PARTY-NOTICES.txt -t $out/share/doc/opencode-native
          # A wrapper, not a symlink: the client locates its folder from the path it was started by.
          makeBinaryWrapper $dir/opencode-native $out/bin/opencode-native
          runHook postInstall
        '';
        meta.mainProgram = "opencode-native";
        meta.platforms = builtins.attrNames nativeSources;
      };
    in
    {
      # opencode.json as one value every module can add to: attribute sets merge, lists concatenate
      # (`lib.mkAfter` puts a module's entries last), and two modules setting the same leaf is an error.
      options.opencode.settings = lib.mkOption {
        inherit (json) type;
        default = { };
        description = "Contents of ~/.config/opencode/opencode.json.";
      };
      options.opencode.native.enable = lib.mkEnableOption "opencode-native, the preview Rust terminal client, on the Nix opencode server";

      config = lib.mkMerge [
        {
          # OpenCode orchestration: an orchestrator on the parent session's model (orchestrator.md sets no
          # model, so it inherits one) fanning out to workers pinned to a cheap model (see opencode/).
          xdg.configFile."opencode/agents".source = ../opencode/agents;
          xdg.configFile."opencode/commands".source = ../opencode/commands;
          xdg.configFile."opencode/skills".source = ../opencode/skills;
          xdg.configFile."opencode/AGENTS.md".source = ../opencode/AGENTS.md;
          # The running server follows these links to their store paths once and watches those, so a
          # switch that repoints them goes unnoticed. Reload it afterwards (running sessions continue
          # with the new configuration at their next step). Only when its registered server is alive:
          # a client that finds none starts a stray server of its own.
          home.activation.opencodeReload = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
            reg="$HOME/.local/state/opencode/service.json"
            pid=$(${lib.getExe pkgs.jq} -r '.pid // empty' "$reg" 2>/dev/null || true)
            if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
              run ${lib.getExe master.opencode} api post /api/location/reload >/dev/null 2>&1 || true
            fi
          '';
          # Orchestration depends on these experimental flags (subagent_depth 2: session, orchestrator,
          # workers) and the cheap `general` model, so they live in the repo. Both service files stay unmanaged on purpose: ~/.config/opencode/service.json is
          # the port and password, ~/.local/state/opencode/service.json the running server's registration.
          # MCP servers are added by the modules that package them, not in the file: they need store
          # paths and this host's home.
          opencode.settings = lib.importJSON ../opencode/opencode.json;
          xdg.configFile."opencode/opencode.json".source =
            json.generate "opencode.json" config.opencode.settings;
        }
        (lib.mkIf config.opencode.native.enable {
          assertions = [
            {
              assertion = lib.versionAtLeast master.opencode.version nativeServerVersion;
              message = "opencode-native ${nativeVersion} needs opencode >= ${nativeServerVersion}, but nixpkgs-master has ${master.opencode.version}: run `nix flake update nixpkgs-master`, or pin an older opencode-native.";
            }
          ];
          # `opencode-native update` can't replace files in the store; bump nativeVersion above instead.
          home.packages = [ native ];
        })
      ];
    };
}
