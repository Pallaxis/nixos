{inputs, ...}: {
  # expansion of cli system for desktop use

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

  # flake.modules.darwin.system-desktop = {
  #   imports = with inputs.self.modules.darwin; [
  #     system-cli
  #   ];
  # };

  flake.modules.homeManager.system-desktop = {
    imports = with inputs.self.modules.homeManager; [
      system-cli

      environment
      firefox
      brave-origin
      quickshell

      opencode
      codex
    ];
  };
}
