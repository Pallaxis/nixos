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

  flake.modules.homeManager.system-desktop = {pkgs, ...}: {
    imports = with inputs.self.modules.homeManager; [
      environment
      firefox
      brave-origin

      opencode
      codex
    ];

    programs.brave-origin = {
      extensions = ["oboonakemofpalcgghocfoadofidjkkk"]; # KeePassXC-Browser
      nativeMessagingHosts = [pkgs.keepassxc];
    };
  };
}
