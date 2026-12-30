# Crypt (https://github.com/anomalyco/crypt), local-first mail, Linux only: the package, the user service, the
# MCP server in opencode.json, and the rules that keep agents from sending mail.
{
  flake.modules.homeManager.cli =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      # Only `inboxctl`: the headless service (`inboxctl serve`) and its MCP server (`inboxctl mcp`). Pinned from the
      # signed dev feed (https://anoma.ly/release/crypt/desktop/dev.json), which lists this deb's SHA-256. With each
      # bump, re-derive sendTools and manageTools from `mcp_tool_tier` in client/mcp_catalog.blood at that build's
      # commit (dev-N is run N of release.yml).
      version = "0.0.0-dev-119"; # anomalyco/crypt a020832
      deb = {
        url = "https://anoma.ly/release/crypt/files/c7d9dd4e5b647ae623dcbe8c4d50a9a3ddf1abdbba231f459eb24750967c548a/Crypt-linux-x64.deb";
        sha256 = "c7d9dd4e5b647ae623dcbe8c4d50a9a3ddf1abdbba231f459eb24750967c548a";
      };

      # Agents may do anything with mail except send; Eric sends the drafts they leave. Three layers keep it so:
      #  1. Accounts are meant to have no outgoing server, so Crypt has nothing to send with.
      #  2. opencode denies Crypt's send tools, and any shell run of inboxctl (`agents allow` would turn sending on).
      #  3. Crypt's own switch: send stays off (never `inboxctl agents allow opencode send`), so Crypt refuses every
      #     send whatever opencode allows. It starts off, and so does manage (labels, screener, preferences, saving
      #     attachments), which Eric can grant at a terminal: `inboxctl agents allow opencode manage`.

      # Crypt's send tier.
      sendTools = [
        "send_draft"
        "send_email"
        "reply"
        "forward"
        "send_later"
        "reschedule_send"
        "unsubscribe"
      ];
      # The manage-tier tool that widens what an account allows. Adding accounts, hooks and remote access have no tools.
      manageTools = [ "allow_account_writes" ];

      crypt = pkgs.stdenv.mkDerivation {
        pname = "crypt-inboxctl";
        inherit version;
        src = pkgs.fetchurl deb;
        nativeBuildInputs = [
          pkgs.dpkg
          pkgs.autoPatchelfHook
        ];
        # The desktop app, the service and the CLI are one binary, linked against the desktop's libraries.
        buildInputs = with pkgs; [
          stdenv.cc.cc.lib
          dbus
          fontconfig
          freetype
          harfbuzz
          libxcb
          libxkbcommon
          openssl
          sqlite
          wayland
        ];
        runtimeDependencies = [ pkgs.libsecret ]; # dlopened for the account passwords in gnome-keyring
        unpackPhase = "dpkg-deb --fsys-tarfile $src | tar -x ./usr/bin/inbox ./usr/lib/crypt ./usr/share/crypt/web";
        # It acts as the CLI only under the name `inboxctl`, and finds its libraries and web UI beside itself, so it
        # is installed under that name alone and not wrapped (the shell rule below matches the name too).
        installPhase = ''
          install -Dm755 usr/bin/inbox $out/bin/inboxctl
          mkdir -p $out/lib $out/share/crypt
          cp -r usr/lib/crypt $out/lib/crypt
          cp -r usr/share/crypt/web $out/share/crypt/web
        '';
        dontStrip = true;
        meta.mainProgram = "inboxctl";
        meta.platforms = [ "x86_64-linux" ];
      };

      # 0.2 moved the mail store from inbox.sqlite to mail.sqlite3, and `serve` starts an empty one if it is missing.
      # Copy the old store over first; it is only read, so an older generation still opens it.
      migrateStore = pkgs.writeShellScript "crypt-migrate-store" ''
        profile=${config.xdg.dataHome}/ly.anoma.inbox/profile
        if [ -e "$profile/inbox.sqlite" ] && [ ! -e "$profile/mail.sqlite3" ]; then
          exec ${lib.getExe crypt} --profile "$profile" migrate
        fi
      '';

      # `deny` for every tool in the lists, after the blanket allow: last match wins.
      denyCrypt = tool: {
        action = "crypt_${tool}";
        resource = "*";
        effect = "deny";
      };
    in
    {
      config = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
        home.packages = [ crypt ]; # inboxctl: `service status`, `agents`, `account list`

        opencode.settings = {
          mcp.servers.crypt = {
            type = "local";
            # The running crypt service; "opencode" is the client name `inboxctl agents` shows.
            command = [
              (lib.getExe crypt)
              "mcp"
              "--client"
              "opencode"
            ];
            cwd = config.home.homeDirectory;
            pool = true;
          };
          # No inboxctl from a shell (see above).
          permissions = lib.mkAfter (
            [
              {
                action = "shell";
                resource = "*inboxctl*";
                effect = "deny";
              }
              {
                action = "crypt_*";
                resource = "*";
                effect = "allow";
              }
            ]
            ++ map denyCrypt (sendTools ++ manageTools)
          );
        };

        # The mail replica, sync, the browser UI on loopback and the endpoint `inboxctl mcp` talks to. It starts
        # with the graphical session, not at boot, because account passwords live in gnome-keyring, which unlocks
        # at login. Remote access stays off (never `inboxctl remote on`).
        systemd.user.services.crypt = {
          Unit = {
            Description = "Crypt mail service";
            After = [ "graphical-session.target" ];
            PartOf = [ "graphical-session.target" ];
          };
          Service = {
            ExecStartPre = migrateStore;
            TimeoutStartSec = "15min"; # the first start copies and reindexes all mail
            ExecStart = "${lib.getExe crypt} serve";
            Restart = "on-failure";
            RestartSec = 5;
          };
          Install.WantedBy = [ "graphical-session.target" ];
        };
      };
    };
}
