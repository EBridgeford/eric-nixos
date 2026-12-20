# OpenCode's configuration files: the orchestration set in ../opencode and the generated opencode.json.
# Other modules add their MCP servers and permissions through `opencode.settings` (crypt.nix,
# whatsup.nix, and browse in home.nix). Also the OpenCode packages, all from one revision of the
# `opencode` flake input and exported as this flake's packages.<system>.{opencode,opencode-desktop,
# opencode-native}: the CLI and the server the background service runs (services.nix, darwin.nix),
# Desktop, and opencode-native, the preview Rust client (off by default). Also opencode-native-test, a
# client from the `opencode-test` input on that same server (off by default).
{ inputs, ... }:
{
  perSystem =
    { pkgs, lib, ... }:
    let
      inherit (pkgs.stdenv.hostPlatform) system isLinux;
      src = inputs.opencode;
      upstream = inputs.opencode.packages.${system};

      # The channel picks the service files: `latest` (what releases ship) registers in service.json and
      # reads its port and password from ~/.config/opencode/service.json, and keeps the TUI's state.
      # Upstream's Nix build says `prod`, which uses service-prod.json, a port of its own and fresh TUI
      # state, and migrates none of it (anomalyco/opencode#70268). Updates come from the input.
      opencode = upstream.opencode.overrideAttrs (old: {
        env = old.env // {
          OPENCODE_CHANNEL = "latest";
        };
        postFixup = (old.postFixup or "") + ''
          wrapProgram $out/bin/opencode --set OPENCODE_DISABLE_AUTOUPDATE true
        '';
      });

      # Desktop around that same CLI and service file. nix/hashes.json at v2.6.3 also lacks the hash of
      # the `rune` git revision packages/desktop/Cargo.lock pins; drop that entry once the tag has it.
      upstreamHashes = lib.importJSON "${src}/nix/hashes.json";
      opencode-desktop =
        (upstream.desktop.override {
          inherit opencode;
          desktopHashes = upstreamHashes.desktop // {
            cargoGit = upstreamHashes.desktop.cargoGit // {
              "https://github.com/anomalyco/rune#3e3d6b32e1c2fa48f766f497515ac61e8abeb7fa" =
                "sha256-AZDlNqSMb8Ff5cTpMWWjerIIdCZyGmBzD0Z1PZEnL+s=";
            };
          };
        }).overrideAttrs
          (old: {
            env = old.env // {
              OPENCODE_RUNE_SERVICE_FILE = "service.json";
            };
            # ghostty's libsystem_override.sh runs `xcrun nmedit`, and upstream adds only cctools.libtool.
            # Just nmedit, so the rest of cctools doesn't shadow the stdenv's ar, nm and strip.
            nativeBuildInputs =
              old.nativeBuildInputs
              ++ lib.optional pkgs.stdenv.hostPlatform.isDarwin (
                pkgs.runCommand "nmedit" { } ''
                  mkdir -p $out/bin
                  ln -s ${pkgs.cctools}/bin/nmedit $out/bin/nmedit
                ''
              );
          });

      # opencode-native (packages/cli-rs) from a source tree: `opencode`'s for opencode-native. It links
      # OpenTUI's native library statically, which upstream installs from OpenTUI's release zip
      # (script/opentui-native.ts, checked against the sha256 table in that script). The pin and the hash
      # are read from the source here, so bumping the `opencode` input is the whole update.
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
        # The client alone: it doesn't depend on the `opencode` derivation, so changing the server doesn't
        # rebuild it.
        pkgs.rustPlatform.buildRustPackage {
          pname = "opencode-native-client";
          inherit version;
          # The client's crates, plus the sounds crates/tui embeds from packages/ui, not the whole repository.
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
            allowBuiltinFetchGit = true; # its git crates (psychoscript, a grammar) need no hashes here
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
          # Loaded with dlopen, not linked, so the linker leaves them out of the runpath: sound, the Wayland
          # and X11 clipboards, and the database of the Zed integration.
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
      # The release layout: the client runs the `opencode` beside its real path (symlinks resolved), so
      # the binary is copied, not linked (auto-optimise-store shares the file with `client`).
      opencode-native =
        pkgs.runCommand "opencode-native-${opencode.version}"
          {
            meta.mainProgram = "opencode-native";
            meta.platforms = builtins.attrNames {
              x86_64-linux = null;
              aarch64-darwin = null;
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
      # The client to try ahead of a release: the `opencode-test` input, beside the same `opencode` as
      # opencode-native. Version `local` never restarts the shared service for a newer binary
      # (crates/service/src/connect.rs), the TUI keeps its state under the `native-test` storage channel
      # instead of opencode-native's `latest` (the service channel stays `latest`, so both reach the same
      # server), and the `servers` flag it was built to try is on.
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
      # opencode.json as one value every module can add to: attribute sets merge, lists concatenate
      # (`lib.mkAfter` puts a module's entries last), and two modules setting the same leaf is an error.
      options.opencode.settings = lib.mkOption {
        inherit (json) type;
        default = { };
        description = "Contents of ~/.config/opencode/opencode.json.";
      };
      options.opencode.native.enable = lib.mkEnableOption "opencode-native, the preview Rust terminal client, on the Nix opencode server";
      options.opencode.native.test.enable =
        lib.mkEnableOption "opencode-native-test, the Rust client from the `opencode-test` input, beside opencode-native";

      config = lib.mkMerge [
        {
          # OpenCode orchestration: an orchestrator on the parent session's model (orchestrator.md sets no
          # model, so it inherits one) fanning out to workers pinned to a cheap model (see opencode/).
          # The CLI (whose `opencode` the background service in services.nix and darwin.nix also runs)
          # and Desktop, from one revision of the `opencode` input.
          home.packages = [
            opencode
            opencode-desktop
          ];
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
              run ${lib.getExe opencode} api post /api/location/reload >/dev/null 2>&1 || true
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
          # `opencode-native update` can't replace files in the store; bump the `opencode` input instead.
          home.packages = [ opencode-native ];
        })
        (lib.mkIf config.opencode.native.test.enable {
          home.packages = [ opencode-native-test ];
        })
      ];
    };
}
