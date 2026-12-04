# Audio, Bluetooth, printing, keyring, fonts, graphics, Firefox, removable media,
# viewers, 1Password and the headless OpenCode server (127.0.0.1 only, tunnel in).
{ config, inputs, ... }:
let
  inherit (config) meta;
  home = "/home/${meta.username}";
in
{
  flake.modules.nixos.workstation =
    { pkgs, ... }:
    let
      # Same nixpkgs-master OpenCode as modules/home.nix, so client and server match.
      master = inputs.nixpkgs-master.legacyPackages.${pkgs.stdenv.hostPlatform.system};
    in
    {
      home-manager.sharedModules = [
        ({ pkgs, ... }: {
          services.udiskie.enable = true;
          services.udiskie.automount = true;
          services.udiskie.tray = "auto";
          # gcr-ssh-agent exports SSH_AUTH_SOCK only to the systemd user manager;
          # Hyprland starts from greetd, so export it as a session variable too.
          home.sessionVariables.SSH_AUTH_SOCK = "\${XDG_RUNTIME_DIR:-/run/user/$UID}/gcr/ssh";
          home.packages = with pkgs; [
            pavucontrol
            nautilus
            imv
            mpv
            papers
          ];
          xdg.mimeApps.enable = true;
          xdg.mimeApps.defaultApplications = {
            "text/html" = "firefox.desktop";
            "x-scheme-handler/http" = "firefox.desktop";
            "x-scheme-handler/https" = "firefox.desktop";
            "x-scheme-handler/about" = "firefox.desktop";
            "x-scheme-handler/unknown" = "firefox.desktop";
            "inode/directory" = "org.gnome.Nautilus.desktop";
            "image/png" = "imv.desktop";
            "image/jpeg" = "imv.desktop";
            "image/gif" = "imv.desktop";
            "image/webp" = "imv.desktop";
            "video/mp4" = "mpv.desktop";
            "video/x-matroska" = "mpv.desktop";
            "video/webm" = "mpv.desktop";
            "audio/mpeg" = "mpv.desktop";
            "audio/flac" = "mpv.desktop";
            "application/pdf" = "org.gnome.Papers.desktop";
          };
        })
      ];

      security.rtkit.enable = true;
      services.pipewire.enable = true;
      services.pipewire.alsa.enable = true;
      services.pipewire.pulse.enable = true;
      hardware.bluetooth.enable = true;
      hardware.bluetooth.powerOnBoot = true;
      services.blueman.enable = true;
      # Avahi/mDNS lets CUPS discover network printers; ssh.nix also publishes here.
      services.printing.enable = true;
      services.avahi.enable = true;
      services.avahi.nssmdns4 = true;
      services.avahi.openFirewall = true;
      services.gnome.gnome-keyring.enable = true;
      programs.seahorse.enable = true; # GUI for the gnome-keyring
      fonts.packages = with pkgs; [ noto-fonts-cjk-sans ];
      hardware.graphics.enable = true;
      programs.firefox.enable = true;
      programs.firefox.policies.DisableTelemetry = true;
      programs.firefox.policies.DisablePocket = true;
      programs.firefox.policies.DontCheckDefaultBrowser = true;
      services.udisks2.enable = true;
      services.gvfs.enable = true;
      # HM activation applies dconf on a throwaway bus where gvfsd-fuse crashes;
      # pin VFS to local there only, the real session still uses gvfs.
      systemd.services."home-manager-${meta.username}".environment.GIO_USE_VFS = "local";
      programs._1password-gui.enable = true;
      programs._1password-gui.polkitPolicyOwners = [ meta.username ];

      systemd.services.opencode-server = {
        description = "OpenCode headless server";
        wantedBy = [ "multi-user.target" ];
        after = [ "network-online.target" ];
        wants = [ "network-online.target" ];
        # systemd appends /bin, so these resolve to the user's and the system profiles.
        path = [
          "/etc/profiles/per-user/${meta.username}"
          "/run/current-system/sw"
        ]
        ++ (with pkgs; [
          git
          bash
          coreutils
        ]);
        environment.HOME = home;
        serviceConfig = {
          User = meta.username;
          Group = "users";
          WorkingDirectory = home;
          ExecStart = "${master.opencode}/bin/opencode serve --hostname 127.0.0.1 --port 4096";
          # Put OPENCODE_PASSWORD=... here; without it a random password is generated each start.
          EnvironmentFile = "-${home}/.config/opencode/server.env";
          Restart = "on-failure";
          RestartSec = 5;
          # Light hardening only: the agent must still edit projects and run Bun.
          # NoNewPrivileges is omitted so agent-rebuild's passwordless sudo still works.
          PrivateTmp = true;
          ProtectKernelTunables = true;
          ProtectKernelModules = true;
          ProtectControlGroups = true;
          RestrictSUIDSGID = true;
          LockPersonality = true;
        };
      };
    };
}
