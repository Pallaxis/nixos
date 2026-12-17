{inputs, ...}: {
  flake.modules.nixos.system-desktop = {pkgs, ...}: {
    imports = with inputs.self.modules.nixos; [
      system-cli

      environment
      printing
      pulseaudio
      plymouth
      localsend
      brightness
    ];

    # Polkit loads the Quick Unlock action from the system profile.
    environment.systemPackages = [pkgs.keepassxc];
  };

  flake.modules.homeManager.system-desktop = {
    imports = with inputs.self.modules.homeManager; [
      environment
      firefox
      brave-origin

      opencode
      codex
      herdr
    ];

    programs.github-copilot-cli = {
      enable = true;
      mutableSettings = true;
      settings = {
        # Use the terminal’s 16 ANSI colors (Catppuccin Mocha in Foot).
        theme = "default";
        defaultPermissionMode = "assisted";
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
          allowBypass = false;
          userPolicy.filesystem.deniedPaths = [
            "~/.ssh"
            "~/.gnupg"
            "~/.aws"
          ];
        };
      };
    };
  };
}
