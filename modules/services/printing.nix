# CUPS printing. Avahi/mDNS (nssmdns4) lets CUPS discover network
# printers and .local hosts.
_: {
  flake.modules.nixos.printing = {
    services.printing.enable = true;
    services.avahi = {
      enable = true;
      nssmdns4 = true;
      openFirewall = true;
    };
  };
}
