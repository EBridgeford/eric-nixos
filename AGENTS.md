# eric-nixos

A program's state location is bound once in its module and passed at every launch site, never
through a session environment variable. README "State and launch sites" has the rule;
`modules/state-env.nix` enforces it.
