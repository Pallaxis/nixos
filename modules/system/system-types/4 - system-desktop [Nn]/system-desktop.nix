{inputs, ...}: {
  flake.modules.nixos.system-desktop = {
    imports = with inputs.self.modules.nixos; [
      system-cli

      environment
      printing
      pulseaudio
      plymouth
      localsend
      brightness
    ];
  };

  flake.modules.homeManager.system-desktop = {
    imports = with inputs.self.modules.homeManager; [
      environment
      firefox
      brave-origin

      opencode
      codex
    ];
  };
}
