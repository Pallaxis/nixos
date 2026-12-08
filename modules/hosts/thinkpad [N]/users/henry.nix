{inputs, ...}: {
  flake.modules.nixos.thinkpad = {
    imports = with inputs.self.modules.nixos; [
      henry
    ];
    home-manager.users.henry.imports = [
      inputs.self.modules.homeManager.system-desktop
    ];
  };
}
