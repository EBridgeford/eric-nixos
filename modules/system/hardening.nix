# Baseline hardening shared by both hosts. Framework only: no profiles are enforced.
_: {
  flake.modules.nixos.hardening = _: {
    # /tmp stays on disk (zram already covers memory pressure); wipe it at every boot.
    boot.tmp.cleanOnBoot = true;
    # Bound the journal on disk. (extraConfig is gone in 26.11; settings.Journal is the API.)
    services.journald.settings.Journal.SystemMaxUse = "500M";
    # Only root and wheel may talk to the nix daemon / substituters.
    nix.settings.allowed-users = [
      "root"
      "@wheel"
    ];
    boot.kernel.sysctl = {
      "kernel.dmesg_restrict" = 1; # unprivileged users cannot read the kernel log
      "kernel.unprivileged_bpf_disabled" = 1; # close the unprivileged eBPF attack surface
    };
    # Framework only: enables the LSM, no AppArmor profiles are enforced yet.
    security.apparmor.enable = true;
    # sudo-rs (memory-safe) replaces classic sudo; the module disables security.sudo
    # itself and installs /run/wrappers/bin/sudo, which nh and scripts call.
    security.sudo-rs = {
      enable = true;
      # Only wheel may execute the setuid sudo binary at all.
      execWheelOnly = true;
    };
  };
}
