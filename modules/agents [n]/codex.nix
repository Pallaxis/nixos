{
  flake.modules.homeManager.codex = {
    config,
    lib,
    pkgs,
    ...
  }: let
    inherit (config.home) homeDirectory;
  in {
    home.packages = [pkgs.bubblewrap];

    programs.codex = {
      enable = true;
      mutableSettings = true;
      settings = {
        approvals_reviewer = "auto_review";
        default_permissions = "protected";
        permissions.protected = {
          extends = ":workspace";
          # Linux needs direct networking to connect to the SSH agent for Git signing.
          network.enabled = true;
          filesystem = {
            "${homeDirectory}/.ssh" = "deny";
            "${homeDirectory}/.gnupg" = "deny";
            "${homeDirectory}/.aws" = "deny";
          };
        };
      };
    };

    # The mutable settings merge retains the legacy sandbox mode, which conflicts with default_permissions.
    home.activation.migrateCodexSandbox = lib.hm.dag.entryAfter ["codexMutableSettings"] ''
      run ${pkgs.gnused}/bin/sed -i '1,/^\[/{ /^sandbox_mode = "workspace-write"$/d; }' "${homeDirectory}/.codex/config.toml"
    '';
  };
}
