{inputs, ...}: {
  flake.modules.nixos.zombie = {
    imports = with inputs.self.modules.nixos; [
      henry
    ];
    home-manager.users.henry.imports = [
      inputs.self.modules.homeManager.system-desktop
    ];
  };
}
