# OpenCode: the CLI, Desktop and the opencode-native clients (this flake's packages), and the config in ../opencode.
# Other modules extend opencode.json through `opencode.settings`. Everything comes from one revision of the `opencode`
# input; the background service runs the same CLI (services.nix, darwin.nix).
{ inputs, ... }:
{
  perSystem =
    { pkgs, lib, ... }:
    let
      inherit (pkgs.stdenv.hostPlatform) system isLinux;
      src = inputs.opencode;
      upstream = inputs.opencode.packages.${system};

      # Channel `latest` (what releases ship) registers in service.json and reads its port and password from
      # ~/.config/opencode/service.json; upstream's `prod` uses service-prod.json (anomalyco/opencode#70268).
      # nix/hashes.json at v2.6.7 has a stale node_modules hash for x86_64-linux (dev has moved on); drop this
      # once a tag's hash builds. Other systems keep upstream's.
      nodeModulesHash = { x86_64-linux = "sha256-sEpEq1jjM71fbwWG5+zAj7if8V97k7hrPAZiTOAGBcA="; }.${system} or null;
      upstreamOpencode =
        if nodeModulesHash == null then
          upstream.opencode
        else
          upstream.opencode.override {
            node_modules = upstream.opencode.node_modules.override { hash = nodeModulesHash; };
          };
      opencode = upstreamOpencode.overrideAttrs (old: {
        env = old.env // {
          OPENCODE_CHANNEL = "latest";
        };
        postFixup = (old.postFixup or "") + ''
          wrapProgram $out/bin/opencode --set OPENCODE_DISABLE_AUTOUPDATE true
        '';
      });

      # Desktop around that same CLI. nix/hashes.json at v2.6.7 lacks the hash of the `rune` git revision that
      # packages/desktop/Cargo.lock pins; drop that entry once the tag has it.
      upstreamHashes = lib.importJSON "${src}/nix/hashes.json";
      opencode-desktop =
        (upstream.desktop.override {
          inherit opencode;
          desktopHashes = lib.recursiveUpdate upstreamHashes.desktop {
            cargoGit."https://github.com/anomalyco/rune#591bc516d500b169855c176a50eab40f38c11dec" =
              "sha256-uohehumJeJS1fUV3nCdQYwJjmxa/8ZgfVw/RaGyNfJ0=";
          };
        }).overrideAttrs
          (old: {
            env = old.env // {
              OPENCODE_RUNE_SERVICE_FILE = "service.json";
            };
            # ghostty's libsystem_override.sh runs `xcrun nmedit`. Only nmedit: the rest of cctools would shadow ar, nm, strip.
            nativeBuildInputs =
              old.nativeBuildInputs
              ++ lib.optional pkgs.stdenv.hostPlatform.isDarwin (
                pkgs.runCommand "nmedit" { } ''
                  mkdir -p $out/bin
                  ln -s ${pkgs.cctools}/bin/nmedit $out/bin/nmedit
                ''
              );
          });

      # opencode-native (packages/cli-rs) from a source tree. Its OpenTUI library is linked statically; upstream
      # fetches it from a release zip checked against the sha256 table in script/opentui-native.ts. Both the pin
      # and the hash are read from the source, so bumping the `opencode` input is the whole update.
      nativeClient =
        { src, version }:
        let
          cliRs = "${src}/packages/cli-rs";
          flat = file: lib.replaceStrings [ "\n" ] [ " " ] (builtins.readFile file);
          opentuiVersion = builtins.head (
            builtins.match ''.*opentui = \{ version = "=([^"]+)".*'' (flat "${cliRs}/Cargo.toml")
          );
          opentuiPlatform =
            {
              x86_64-linux = "linux-x64";
              aarch64-darwin = "darwin-arm64";
            }
            .${system};
          opentuiSha256 = builtins.head (
            builtins.match ''.*"v${opentuiVersion}": \{[^}]*"${opentuiPlatform}": "([0-9a-f]{64})".*'' (
              flat "${cliRs}/script/opentui-native.ts"
            )
          );
          opentui =
            pkgs.runCommand "opentui-native-${opentuiVersion}"
              {
                src = pkgs.fetchurl {
                  url = "https://github.com/anomalyco/opentui/releases/download/v${opentuiVersion}/opentui-native-v${opentuiVersion}-${opentuiPlatform}.zip";
                  sha256 = opentuiSha256;
                };
                nativeBuildInputs = [ pkgs.unzip ];
              }
              ''
                unzip -q $src -d $out
              '';
        in
        # The client alone, so a server change doesn't rebuild it.
        pkgs.rustPlatform.buildRustPackage {
          pname = "opencode-native-client";
          inherit version;
          # Only the crates, and the sounds that crates/tui embeds from packages/ui.
          src = pkgs.runCommand "opencode-native-source" { } ''
            mkdir -p $out/packages/ui/src/assets
            cp -r ${src}/packages/cli-rs $out/packages/
            cp -r ${src}/packages/ui/src/assets/audio $out/packages/ui/src/assets/
            cp ${src}/LICENSE $out/
          '';
          cargoRoot = "packages/cli-rs";
          buildAndTestSubdir = "packages/cli-rs";
          cargoLock = {
            lockFile = "${cliRs}/Cargo.lock";
            allowBuiltinFetchGit = true; # its git crates (psychoscript, a grammar) need no hashes
          };
          cargoBuildFlags = [
            "--bin"
            "opencode-native"
          ];
          buildType = "dist"; # the release archives' profile: thin LTO, one codegen unit
          doCheck = false; # the parity suites run against the TypeScript client
          env = {
            OPENTUI_LIB_DIR = "${opentui}";
            OPENCODE_VERSION = version;
            OPENCODE_NATIVE_COMMIT = src.rev;
          };
          postInstall = ''
            install -Dm644 LICENSE -t $out/share/doc/opencode-native
          '';
          # dlopen'ed, not linked, so the linker leaves them out of the runpath (sound, Wayland/X11 clipboards, Zed's db).
          postFixup = lib.optionalString isLinux ''
            patchelf --add-rpath ${
              lib.makeLibraryPath (
                with pkgs;
                [
                  alsa-lib
                  libpulseaudio
                  sqlite
                  wayland
                  libxcb
                ]
              )
            } $out/bin/opencode-native
          '';
        };

      client = nativeClient {
        inherit src;
        inherit (opencode) version;
      };
      # The release layout: the client runs `opencode` beside its real path, so the binary is copied, not linked.
      opencode-native =
        pkgs.runCommand "opencode-native-${opencode.version}"
          {
            meta = {
              mainProgram = "opencode-native";
              platforms = [
                "aarch64-darwin"
                "x86_64-linux"
              ];
            };
          }
          ''
            dir=$out/libexec/opencode-native
            mkdir -p $dir $out/bin
            cp ${client}/bin/opencode-native $dir/
            ln -s ${lib.getExe opencode} $dir/opencode
            ln -s $dir/opencode-native $out/bin/opencode-native
            cp -r ${client}/share $out/
          '';

      # The client to try before a release, beside the same `opencode`. Version `local` never restarts the shared
      # service for a newer binary (crates/service/src/connect.rs), and its TUI state lives in the `native-test` channel.
      opencode-native-test =
        let
          testClient = nativeClient {
            src = inputs.opencode-test;
            version = "local";
          };
        in
        pkgs.runCommand "opencode-native-test-${inputs.opencode-test.shortRev}"
          {
            nativeBuildInputs = [ pkgs.makeWrapper ];
            meta = opencode-native.meta // {
              mainProgram = "opencode-native-test";
            };
          }
          ''
            dir=$out/libexec/opencode-native-test
            mkdir -p $dir
            cp ${testClient}/bin/opencode-native $dir/
            ln -s ${lib.getExe opencode} $dir/opencode
            makeWrapper $dir/opencode-native $out/bin/opencode-native-test \
              --set OPENCODE_TUI_CHANNEL native-test \
              --set OPENCODE_FLAGS servers
          '';
    in
    {
      packages = {
        inherit
          opencode
          opencode-desktop
          opencode-native
          opencode-native-test
          ;
      };
    };

  flake.modules.homeManager.cli =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      json = pkgs.formats.json { };
      inherit (inputs.self.packages.${pkgs.stdenv.hostPlatform.system})
        opencode
        opencode-desktop
        opencode-native
        opencode-native-test
        ;
    in
    {
      options.opencode = {
        # One value every module can add to: attrsets merge and lists concatenate (`lib.mkAfter` puts a module's
        # entries last); two modules setting the same leaf is an error.
        settings = lib.mkOption {
          inherit (json) type;
          default = { };
          description = "Contents of ~/.config/opencode/opencode.json.";
        };
        native.enable = lib.mkEnableOption "opencode-native, the preview Rust terminal client, on the Nix opencode server";
        native.test.enable = lib.mkEnableOption "opencode-native-test, the Rust client from the `opencode-test` input";
      };

      config = {
        # `opencode-native update` can't replace files in the store: bump the input instead.
        home.packages = [
          opencode
          opencode-desktop
        ]
        ++ lib.optional config.opencode.native.enable opencode-native
        ++ lib.optional config.opencode.native.test.enable opencode-native-test;

        xdg.configFile = {
          # orchestrator.md sets no model, so it inherits the parent session's; workers are pinned to a cheap one.
          "opencode/agents".source = ../opencode/agents;
          "opencode/commands".source = ../opencode/commands;
          "opencode/skills".source = ../opencode/skills;
          "opencode/AGENTS.md".source = ../opencode/AGENTS.md;
          "opencode/opencode.json".source = json.generate "opencode.json" config.opencode.settings;
        };

        # The running server follows these links once and never re-reads them, so reload it after a switch. Only
        # when its registered server is alive: a client that finds none starts a stray one.
        home.activation.opencodeReload = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
          reg="$HOME/.local/state/opencode/service.json"
          pid=$(${lib.getExe pkgs.jq} -r '.pid // empty' "$reg" 2>/dev/null || true)
          if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
            run ${lib.getExe opencode} api post /api/location/reload >/dev/null 2>&1 || true
          fi
        '';

        # Orchestration needs these experimental flags (subagent_depth 3: an orchestrator can hand an area to another) and the cheap `general` model. The two
        # service files stay unmanaged: they hold the port, password and the running server's registration.
        opencode.settings = lib.importJSON ../opencode/opencode.json;
      };
    };
}
