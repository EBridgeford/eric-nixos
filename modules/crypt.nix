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
      # bump, re-derive sendTools from the source at that build's commit (dev-N is run N of release.yml). The mail
      # store is schema 27, which 0.1.0 can't open, so there is no pinning back.
      version = "0.0.0-dev-23"; # anomalyco/crypt 1664397
      deb = {
        url = "https://anoma.ly/release/crypt/files/8ddfc97c75fc8c6f078a2e94331d331dac8dd0c962eb9cf5cb1dd8c022a7d877/Crypt-linux-x64.deb";
        sha256 = "8ddfc97c75fc8c6f078a2e94331d331dac8dd0c962eb9cf5cb1dd8c022a7d877";
      };

      # Agents may do anything with mail except send; Eric sends the drafts they leave. Three layers keep it so:
      #  1. Accounts are added with `--read-only` and no SMTP, so Crypt has nothing to send with. `inboxctl mail
      #     policy ACCOUNT` then allows marking, filing and saving drafts, never sending.
      #  2. opencode denies Crypt's send tools, and any shell run of inboxctl (`mail smtp` would add an outgoing
      #     server; `agents allow` would turn sending on).
      #  3. Crypt's own switch: send stays off (never `inboxctl agents allow opencode send`), so Crypt refuses every
      #     send whatever opencode allows. manage is on (Eric grants it once, at a terminal), so agents can do setup
      #     (labels, rules, screener, preferences, attachments); `manageTools` denies the setup tools that could open a way to send.

      # Crypt's "send" tier (`Tier::Send` in crates/inbox-server/src/agents: writes.rs, compose.rs, mail_controls.rs),
      # plus `run_command`, which runs any engine command, sending ones included.
      sendTools = [
        "send_draft"
        "send_email"
        "reply"
        "forward"
        "send_later"
        "reschedule_send"
        "unsubscribe"
        "run_command"
      ];
      # Manage-tier tools that could open a way to send: new accounts and sign-ins (an IMAP account brings its outgoing
      # server; a Google sign-in can carry Gmail's send scope), hooks (they run a command as Eric), and service routes
      # and the preferred server (remote access, routing an account through a Mac that can send).
      manageTools = [
        "add_account"
        "add_imap_account"
        "sign_in_again"
        "move_google_account"
        "add_google_client"
        "adopt_google_clients"
        "upsert_hook"
        "test_hook"
        "service"
        "set_preferred_server"
      ];

      crypt = pkgs.stdenv.mkDerivation {
        pname = "crypt-inboxctl";
        inherit version;
        src = pkgs.fetchurl deb;
        nativeBuildInputs = [
          pkgs.dpkg
          pkgs.autoPatchelfHook
        ];
        buildInputs = [ pkgs.stdenv.cc.cc.lib ]; # libgcc_s; the rest is glibc
        # Only the service and its web UI, as Crypt's own installer takes them.
        unpackPhase = "dpkg-deb --fsys-tarfile $src | tar -x ./usr/bin/inboxctl ./usr/share/crypt/web";
        # The service finds the web UI at <exe>/../share/crypt/web, so the binary is not wrapped.
        installPhase = ''
          install -Dm755 usr/bin/inboxctl $out/bin/inboxctl
          mkdir -p $out/share/crypt
          cp -r usr/share/crypt/web $out/share/crypt/web
        '';
        dontStrip = true;
        meta.mainProgram = "inboxctl";
        meta.platforms = [ "x86_64-linux" ];
      };

      # `deny` for every tool in the lists, after the blanket allow: last match wins.
      denyCrypt = tool: {
        action = "crypt_${tool}";
        resource = "*";
        effect = "deny";
      };
    in
    {
      config = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
        home.packages = [ crypt ]; # inboxctl: add accounts (always --read-only), `service status`, `agents`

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
            ExecStart = "${lib.getExe crypt} serve";
            Restart = "on-failure";
            RestartSec = 5;
          };
          Install.WantedBy = [ "graphical-session.target" ];
        };
      };
    };
}
