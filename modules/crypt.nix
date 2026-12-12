# Crypt (https://github.com/anomalyco/crypt): local-first mail, Linux only. This file is all of it:
# the package, the user service, the MCP server in opencode.json and the no-sending rules.
{
  flake.modules.homeManager.cli =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      # Only `inboxctl` is packaged: it is both the headless service (`inboxctl serve`) and the MCP
      # server agents use (`inboxctl mcp`); it never updates itself. Pinned from the signed stable feed
      # (https://anoma.ly/release/crypt/desktop/stable.json): its Ed25519-signed update-json lists this
      # deb's SHA-256. Bump version, url and hash together, from that feed.
      version = "0.1.0";
      deb = {
        url = "https://anoma.ly/release/crypt/files/f17b0ffce6fb4dd3282ce1e9e1967a6331dc4745c97a60d9f12d1e550047603d/Crypt-linux-x64.deb";
        sha256 = "f17b0ffce6fb4dd3282ce1e9e1967a6331dc4745c97a60d9f12d1e550047603d";
      };
      # Agents may do anything with mail (read, draft, mark, star, archive, trash, labels) except send.
      # Eric sends, from Gmail or Fastmail, the drafts agents leave in the account's Drafts folder.
      #  1. The hard rule: accounts are added with `--read-only` and no SMTP, so Crypt has nothing to send
      #     with, whoever asks. Mailbox writes are then turned on (`inboxctl mail policy ACCOUNT`), which
      #     enables marking, filing and saving drafts on the server, never sending.
      #  2. opencode denies Crypt's send tools (its "send" tier: a send, a scheduled send, an
      #     unsubscribe), and running inboxctl from a shell, the way to add an outgoing server
      #     (`inboxctl mail smtp`).
      #  3. Crypt's own per-agent send/manage switches stay off (never `inboxctl agents allow`): that
      #     refuses sends through `run_command` and setup tools (accounts, servers, hooks) as well.
      sendTools = [
        "send_draft"
        "send_later"
        "reschedule_send"
        "unsubscribe"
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
        # Only the service and its browser UI, as Crypt's own server installer takes them.
        unpackPhase = "dpkg-deb --fsys-tarfile $src | tar -x ./usr/bin/inboxctl ./usr/share/crypt/web";
        # The service finds the web UI at <exe>/../share/crypt/web, so no wrapper around the binary.
        installPhase = ''
          install -Dm755 usr/bin/inboxctl $out/bin/inboxctl
          mkdir -p $out/share/crypt
          cp -r usr/share/crypt/web $out/share/crypt/web
        '';
        dontStrip = true;
        meta.mainProgram = "inboxctl";
        meta.platforms = [ "x86_64-linux" ];
      };
    in
    {
      config = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
        # inboxctl: add accounts (always --read-only), `service status`, `agents`
        home.packages = [ crypt ];

        opencode.settings = {
          mcp.servers.crypt = {
            type = "local";
            # Talks to the running crypt service; "opencode" is the client name `inboxctl agents` shows.
            command = [
              (lib.getExe crypt)
              "mcp"
              "--client"
              "opencode"
            ];
            cwd = config.home.homeDirectory;
            pool = true;
          };
          # Last match wins: allow every Crypt tool, then deny the ones that send. No inboxctl from
          # a shell (`inboxctl mail smtp` would give Crypt an outgoing server).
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
            ++ map (tool: {
              action = "crypt_${tool}";
              resource = "*";
              effect = "deny";
            }) sendTools
          );
        };

        # Crypt's service: the mail replica, sync, the browser UI on loopback and the endpoint
        # `inboxctl mcp` talks to. It starts with the graphical session, not at boot: account passwords
        # live in gnome-keyring, which unlocks at login. Remote access stays off (never `inboxctl remote on`).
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
