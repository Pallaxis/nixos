{inputs, ...}: {
  flake.modules.nixos.night = {
    imports = with inputs.self.modules.nixos; [
      henry
    ];
    home-manager.users.henry.imports = [
      inputs.self.modules.homeManager.system-desktop
    ];
  };
}
