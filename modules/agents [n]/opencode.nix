{
  flake.modules.homeManager.opencode = {
    agentCredentialDirs,
    lib,
    ...
  }: {
    programs.opencode = {
      enable = true;

      settings.agents = {
        build.model = "openai/gpt-6.2-sol#medium";
        plan.model = "openai/gpt-6.2-astra#medium";
      };

      # OpenCode uses the last matching rule. Keep credential denials last.
      settings.permissions = let
        rule = action: resource: effect: {inherit action resource effect;};
        paths = dir: [dir "${dir}/*" "*/${dir}" "*/${dir}/*"];
        denyDirectory = dir:
          lib.concatMap (path: [
            (rule "read" path "deny")
            (rule "edit" path "deny")
            (rule "external_directory" path "deny")
          ]) (
            if lib.hasPrefix "/" dir
            then [dir "${dir}/*"]
            else paths dir
          )
          ++ [(rule "shell" "*${dir}*" "deny")];
      in
        [
          # Internal edit targets are relative. External ones are absolute.
          (rule "edit" "/*" "ask")
          (rule "edit" "/tmp/*" "allow")
          (rule "edit" "../*" "ask")
          (rule "edit" "*/../*" "ask")
          (rule "read" ".env" "allow")
          (rule "read" ".env.*" "allow")
          (rule "read" "*/.env" "allow")
          (rule "read" "*/.env.*" "allow")

          (rule "shell" "sops *" "ask")
          (rule "shell" "sudo sops *" "ask")
          (rule "shell" "git *" "ask")
          (rule "shell" "git status *" "allow")
          (rule "shell" "git --no-optional-locks status *" "allow")
          (rule "shell" "git diff" "allow")
          (rule "shell" "git log" "allow")
          (rule "shell" "git show" "allow")
          (rule "shell" "git diff --cached" "allow")
          (rule "shell" "git diff --stat" "allow")
          (rule "shell" "git diff --check" "allow")
          (rule "shell" "git log --oneline" "allow")
          (rule "shell" "git log --oneline -?" "allow")
          (rule "shell" "git log --oneline -??" "allow")
          (rule "shell" "git diff --cached --stat" "allow")
          (rule "shell" "git diff --cached --check" "allow")
          (rule "shell" "git show --stat" "allow")
          (rule "shell" "git show HEAD" "allow")
          (rule "shell" "git branch --show-current" "allow")
          (rule "shell" "git rev-parse *" "allow")
          (rule "shell" "*.git/*" "ask")
          (rule "shell" "*.git" "ask")
          (rule "shell" "*.config/opencode/*" "ask")
          (rule "shell" "*.opencode/*" "ask")
        ]
        ++ lib.concatMap (dir: map (path: rule "edit" path "ask") (paths dir)) [
          ".git"
          ".agents"
          ".codex"
          ".config/opencode"
          ".opencode"
        ]
        ++ lib.concatMap denyDirectory agentCredentialDirs;
      settings.plugin = ["@dietrichgebert/ponytail"];
    };
  };
}
