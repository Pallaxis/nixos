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
      # Use the terminal’s 16 ANSI colors (Catppuccin Mocha in Foot).
      settings.theme = "default";
    };
  };
}
