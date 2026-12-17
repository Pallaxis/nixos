{
  flake.modules.homeManager.codex = {
    agentDeniedPaths,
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
        approval_policy = "on-request";
        approvals_reviewer = "user";
        default_permissions = "protected";
        permissions.protected = {
          extends = ":workspace";
          # Linux needs direct networking to connect to the SSH agent for Git signing.
          network.enabled = true;
          filesystem =
            lib.genAttrs (agentDeniedPaths "codex") (_: "deny")
            // {
              # Override the old directory denial retained by mutable settings.
              "${homeDirectory}/.ssh" = "read";
              "${homeDirectory}/.codex/auth.json" = "deny";
              "${homeDirectory}/.codex/config.toml" = "read";
            };
        };
      };
    };

    # Mutable settings retain obsolete rules. The runtime UID is known at activation.
    home.activation.migrateCodexSandbox = lib.hm.dag.entryAfter ["codexMutableSettings"] ''
      run ${pkgs.gnused}/bin/sed -i \
        -e '1,/^\[/{ /^sandbox_mode = "workspace-write"$/d; }' \
        -e '/^\[permissions\.protected\.filesystem\]$/,/^\[/ {
          \|^"/run/secrets\*" = "deny"$|d
          \|^"/run/user/\*/secrets\*" = "deny"$|d
          \|^"/run/user/'"$UID"'/secrets\.d" = "deny"$|d
          /^\[permissions\.protected\.filesystem\]$/a "/run/user/'"$UID"'/secrets.d" = "deny"
        }' "${homeDirectory}/.codex/config.toml"
    '';
  };
}
