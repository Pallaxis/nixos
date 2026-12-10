{inputs, ...}: {
  flake.modules.nixos.homelab = {
    imports = with inputs.self.modules.nixos; [
      henry
    ];
    home-manager.users.henry.imports = [
      inputs.self.modules.homeManager.brave-origin
    ];
  };
}
