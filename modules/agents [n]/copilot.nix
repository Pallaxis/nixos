{
  flake.modules.homeManager.copilot = {agentDeniedPaths, ...}: {
    programs.github-copilot-cli = {
      enable = true;
      mutableSettings = true;
      settings = {
        # Use the terminal’s 16 ANSI colors (Catppuccin Mocha in Foot).
        theme = "default";
        defaultPermissionMode = "assisted";
        assistedApprovalInstructions = ''
          Ask me before bypassing the sandbox or modifying Git metadata, global
          agent settings, or files outside the workspace and temporary directories.
        '';
        allowedUrls = [
          "github.com"
          "api.github.com"
          "raw.githubusercontent.com"
          "docs.github.com"

          "nixos.org"
          "search.nixos.org"
          "wiki.nixos.org"
          "discourse.nixos.org"
          "nix.dev"
          "nix-community.github.io"
          "catppuccin.com"

          "docs.python.org"
          "man7.org"
          "wiki.archlinux.org"
        ];
        sandbox = {
          enabled = true;
          # Allow an approved command to retry outside the inner sandbox.
          allowBypass = true;
          # The automatic workspace grant also makes Git metadata writable.
          addCurrentWorkingDirectory = false;
          userPolicy.filesystem = {
            readwritePaths = ["."];
            readonlyPaths = [
              # A read-only bind of / also makes /dev/null unusable in MXC.
              "/bin"
              "/etc"
              "/home"
              "/lib64"
              "/nix"
              "/run"
              "/srv"
              "/sys"
              "/usr"
              "/var"
              ".git"
              ".agents"
              ".codex"
              "~/.copilot"
            ];
            deniedPaths = agentDeniedPaths "copilot";
          };
        };
      };
    };
  };
}
