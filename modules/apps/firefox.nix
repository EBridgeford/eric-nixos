# Firefox with telemetry/pocket disabled and no default-browser prompt.
_: {
  flake.modules.nixos.firefox = {
    programs.firefox = {
      enable = true;
      policies = {
        DisableTelemetry = true;
        DisablePocket = true;
        DontCheckDefaultBrowser = true;
      };
    };
  };
}
